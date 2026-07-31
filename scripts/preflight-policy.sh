#!/usr/bin/env bash
#
# Predict Azure Policy denials before applying, instead of discovering them as
# a 403 partway through an apply.
#
#   ./scripts/preflight-policy.sh <resource-group> <plan.json>
#
# Reads a `terraform show -json <plan>` document, compares what it intends to
# create against the policy assignments in force on the resource group, and
# prints one line per predicted denial:
#
#   <terraform-address>\t<azure-type>\t<assignment-name>\t<reason>
#
# Exit codes:
#   0  no denials predicted
#   1  denials predicted (lines on stdout)
#   2  could not evaluate (missing tools, unreadable policy, bad input)
#
# This understands the three built-in policy definitions that commonly deny
# infrastructure outright. Any other assignment is reported as unevaluated
# rather than silently assumed safe -- a clean pre-flight is not a promise that
# the apply will succeed.

set -euo pipefail

RG="${1:?usage: $0 <resource-group> <plan.json>}"
PLAN_JSON="${2:?usage: $0 <resource-group> <plan.json>}"

# Built-in policy definition GUIDs (stable, documented by Microsoft).
DEF_ALLOWED_LOCATIONS="e56962a6-4747-49cd-b67b-bf8b01975c4c"
DEF_ALLOWED_VM_SKUS="cccc23c7-8427-4f53-ad12-b6a63eb452b3"
DEF_DENIED_TYPES="6c112d4e-5bc7-47ae-a041-ea2d9dccd749"

command -v jq >/dev/null || { echo "preflight: jq not installed" >&2; exit 2; }
[[ -f "${PLAN_JSON}" ]] || { echo "preflight: no such plan file: ${PLAN_JSON}" >&2; exit 2; }

# Terraform resource type -> Azure resource provider type.
#
# Only what this repo's modules create. An unmapped type is reported as
# unevaluated rather than assumed permitted.
tf_to_azure() {
  case "$1" in
  azurerm_kubernetes_cluster) echo "Microsoft.ContainerService/managedClusters" ;;
  azurerm_kubernetes_cluster_node_pool) echo "Microsoft.ContainerService/managedClusters/agentPools" ;;
  azurerm_virtual_network) echo "Microsoft.Network/virtualNetworks" ;;
  azurerm_subnet) echo "Microsoft.Network/virtualNetworks/subnets" ;;
  azurerm_network_security_group) echo "Microsoft.Network/networkSecurityGroups" ;;
  azurerm_public_ip) echo "Microsoft.Network/publicIPAddresses" ;;
  azurerm_linux_virtual_machine) echo "Microsoft.Compute/virtualMachines" ;;
  azurerm_windows_virtual_machine) echo "Microsoft.Compute/virtualMachines" ;;
  azurerm_storage_account) echo "Microsoft.Storage/storageAccounts" ;;
  azurerm_container_registry) echo "Microsoft.ContainerRegistry/registries" ;;
  *) echo "" ;;
  esac
}

ASSIGNMENTS="$(az policy assignment list \
  --resource-group "${RG}" \
  --disable-scope-strict-match \
  -o json 2>/dev/null)" || {
  echo "preflight: cannot read policy assignments on ${RG}" >&2
  echo "preflight: the apply may still be denied; proceeding blind" >&2
  exit 2
}

param_of() { # <definition-guid> <parameter-name> -> newline-separated values
  jq -r --arg def "$1" --arg p "$2" '
    .[]
    | select((.policyDefinitionId | split("/") | last) == $def)
    | .parameters[$p].value // empty
    | .[]
  ' <<<"${ASSIGNMENTS}" 2>/dev/null || true
}

name_of() { # <definition-guid> -> assignment name
  jq -r --arg def "$1" '
    .[] | select((.policyDefinitionId | split("/") | last) == $def) | .name
  ' <<<"${ASSIGNMENTS}" 2>/dev/null | head -1
}

mapfile -t DENIED_TYPES < <(param_of "${DEF_DENIED_TYPES}" listOfResourceTypesNotAllowed)
mapfile -t ALLOWED_LOCATIONS < <(param_of "${DEF_ALLOWED_LOCATIONS}" listOfAllowedLocations)
mapfile -t ALLOWED_SKUS < <(param_of "${DEF_ALLOWED_VM_SKUS}" listOfAllowedSKUs)

contains() { # <needle> <haystack...>  case-insensitive
  local needle="${1,,}"; shift
  local item
  for item in "$@"; do
    [[ "${item,,}" == "${needle}" ]] && return 0
  done
  return 1
}

# Resources the plan intends to create, as: address <TAB> type <TAB> location <TAB> vm_size
PLANNED="$(jq -r '
  .resource_changes // []
  | .[]
  | select(.change.actions | index("create"))
  | [
      .address,
      .type,
      (.change.after.location // ""),
      (.change.after.vm_size // .change.after.size // (.change.after.default_node_pool[0].vm_size // ""))
    ]
  | @tsv
' "${PLAN_JSON}")"

FOUND=0
UNEVALUATED=()
SKU_GAP_WARNINGS=()

while IFS=$'\t' read -r address tftype location vmsize; do
  [[ -z "${address}" ]] && continue

  aztype="$(tf_to_azure "${tftype}")"
  if [[ -z "${aztype}" ]]; then
    UNEVALUATED+=("${address} (${tftype})")
    continue
  fi

  if ((${#DENIED_TYPES[@]})) && contains "${aztype}" "${DENIED_TYPES[@]}"; then
    printf '%s\t%s\t%s\tresource type is on the denied-types list\n' \
      "${address}" "${aztype}" "$(name_of "${DEF_DENIED_TYPES}")"
    FOUND=1
  fi

  if [[ -n "${location}" ]] && ((${#ALLOWED_LOCATIONS[@]})) \
    && ! contains "${location}" "${ALLOWED_LOCATIONS[@]}"; then
    printf '%s\t%s\t%s\tlocation %s is not in the allowed list (%s)\n' \
      "${address}" "${aztype}" "$(name_of "${DEF_ALLOWED_LOCATIONS}")" \
      "${location}" "${ALLOWED_LOCATIONS[*]}"
    FOUND=1
  fi

  # The built-in allowed-SKU policy evaluates Microsoft.Compute/virtualMachines
  # and virtualMachineScaleSets only. It does NOT evaluate managedClusters, and
  # an AKS node pool's scale set is created in the AKS-managed node resource
  # group -- a different resource group, outside a resource-group-scoped
  # assignment. Checking a cluster's node SKU against this policy would raise a
  # denial that never happens, and prompt for an exemption nobody needs.
  case "${aztype}" in
  Microsoft.Compute/virtualMachines | Microsoft.Compute/virtualMachineScaleSets)
    if [[ -n "${vmsize}" ]] && ((${#ALLOWED_SKUS[@]})) \
      && ! contains "${vmsize}" "${ALLOWED_SKUS[@]}"; then
      printf '%s\t%s\t%s\tVM SKU %s is not in the allowed list (%s)\n' \
        "${address}" "${aztype}" "$(name_of "${DEF_ALLOWED_VM_SKUS}")" \
        "${vmsize}" "${ALLOWED_SKUS[*]}"
      FOUND=1
    fi
    ;;
  Microsoft.ContainerService/managedClusters)
    if [[ -n "${vmsize}" ]] && ((${#ALLOWED_SKUS[@]})) \
      && ! contains "${vmsize}" "${ALLOWED_SKUS[@]}"; then
      SKU_GAP_WARNINGS+=("${address} uses ${vmsize}, outside $(name_of "${DEF_ALLOWED_VM_SKUS}") (${ALLOWED_SKUS[*]}) -- but that policy does not reach AKS node pools, so it will NOT be denied")
    fi
    ;;
  esac
done <<<"${PLANNED}"

if ((${#SKU_GAP_WARNINGS[@]})); then
  {
    echo "preflight: WARNING -- node SKUs are outside policy coverage:"
    printf '  %s\n' "${SKU_GAP_WARNINGS[@]}"
    echo "  AKS creates its node scale set in a separate, unwarded resource group."
    echo "  Nothing constrains node size there. Review the SKU and its cost yourself."
  } >&2
fi

if ((${#UNEVALUATED[@]})); then
  {
    echo "preflight: could not evaluate ${#UNEVALUATED[@]} resource(s) -- no type mapping:"
    printf '  %s\n' "${UNEVALUATED[@]}"
  } >&2
fi

# Assignments this script does not understand. A clean pre-flight only means
# nothing KNOWN will be denied.
OTHER="$(jq -r --arg a "${DEF_ALLOWED_LOCATIONS}" --arg b "${DEF_ALLOWED_VM_SKUS}" --arg c "${DEF_DENIED_TYPES}" '
  .[] | select((.policyDefinitionId | split("/") | last) as $d | $d != $a and $d != $b and $d != $c) | .name
' <<<"${ASSIGNMENTS}")"
if [[ -n "${OTHER}" ]]; then
  {
    echo "preflight: ${RG} also has assignments this check does not evaluate:"
    while read -r other_name; do
      [[ -n "${other_name}" ]] && printf '  %s\n' "${other_name}"
    done <<<"${OTHER}"
  } >&2
fi

exit "${FOUND}"
