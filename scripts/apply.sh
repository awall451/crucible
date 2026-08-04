#!/usr/bin/env bash
#
# Init, plan, and apply a stack.
#
#   ./scripts/apply.sh <stack-dir>
#   ./scripts/apply.sh stacks/lab-aks
#
# Creates billable resources. The estimate is printed and confirmed before
# anything is applied.

set -euo pipefail

STACK="${1:?usage: $0 <stack-dir>   e.g. $0 stacks/lab-aks}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

require_tools terraform az jq curl || exit 1
require_azure_login || exit 1

STACK_DIR="$(cd "${REPO_ROOT}/${STACK}" 2>/dev/null && pwd)" || {
  echo "No such stack: ${STACK}"
  exit 1
}

cd "${STACK_DIR}"

[[ -f terraform.tfvars ]] || {
  echo "Missing terraform.tfvars in ${STACK}."
  echo "Copy terraform.tfvars.example and fill it in."
  exit 1
}

INIT_ARGS=(-input=false)
if [[ -f backend.hcl ]]; then
  INIT_ARGS+=(-backend-config=backend.hcl)
else
  echo "Note: no backend.hcl — this stack will use local state."
  echo "Run scripts/bootstrap.sh for remote state before doing anything you care about."
fi

# Read the configured size and count rather than printing a fixed table, which
# goes stale the moment someone changes vm_size and then quietly misleads.
CFG_VM_SIZE="$(grep -oP '^\s*vm_size\s*=\s*"\K[^"]+' terraform.tfvars 2>/dev/null || echo '')"
CFG_REGION="$(grep -oP '^\s*location\s*=\s*"\K[^"]+' terraform.tfvars 2>/dev/null || echo 'eastus2')"
# A single-VM stack has no node_count; treat its absence as one machine rather
# than as "cannot estimate".
CFG_NODES="$(grep -oP '^\s*node_count\s*=\s*\K[0-9]+' terraform.tfvars 2>/dev/null || echo '1')"
[[ -n "${CFG_NODES}" ]] || CFG_NODES=1
CFG_PUBLIC_IP="$(grep -oP '^\s*assign_public_ip\s*=\s*\K(true|false)' terraform.tfvars 2>/dev/null || echo '')"

echo
echo "Cost"
echo

if [[ -n "${CFG_VM_SIZE}" && -n "${CFG_NODES}" ]]; then
  RATE="$(curl -s --max-time 10 \
    "https://prices.azure.com/api/retail/prices?\$filter=serviceName%20eq%20'Virtual%20Machines'%20and%20armRegionName%20eq%20'${CFG_REGION}'%20and%20armSkuName%20eq%20'${CFG_VM_SIZE}'%20and%20priceType%20eq%20'Consumption'" \
    2>/dev/null | jq -r '[.Items[] | select(.meterName | test("Spot|Low Priority")|not) | .retailPrice] | min // empty' 2>/dev/null || echo '')"

  printf '  compute               %s x %s\n' "${CFG_NODES}" "${CFG_VM_SIZE}"
  if [[ -n "${RATE}" ]]; then
    # A cluster carries a load balancer; a single VM does not. Charge the
    # overhead that actually applies rather than a fixed number.
    if [[ -n "${CFG_PUBLIC_IP}" ]]; then
      OVERHEAD=$([[ "${CFG_PUBLIC_IP}" == "true" ]] && echo 0.20 || echo 0.08)
      OVERHEAD_LABEL="public IP + disk"
    else
      OVERHEAD=0.88
      OVERHEAD_LABEL="load balancer, IP, disks"
    fi

    awk -v r="${RATE}" -v n="${CFG_NODES}" -v o="${OVERHEAD}" -v ol="${OVERHEAD_LABEL}" 'BEGIN{
      c=r*n;
      printf "  compute               $%.4f/hr    $%.2f/day\n", c, c*24;
      printf "  %-34s~$%.2f/day\n", ol, o;
      printf "                                   -------------\n";
      printf "  total                              ~$%.2f/day   ~$%.0f/month\n", c*24+o, (c*24+o)*30;
    }'
    echo "  (live retail rate for ${CFG_REGION}; estimate, not a quote)"
    if [[ "${CFG_VM_SIZE}" == "Standard_B1s" ]]; then
      echo "  note: Standard_B1s is free-tier eligible (750 hrs/mo for 12 months,"
      echo "        ONE machine). The public IP is not covered either way."
    fi
  else
    echo "  could not fetch a live rate -- check the module README for figures"
    echo "  fixed overhead (load balancer, IP, disks) is ~\$0.88/day regardless"
  fi
else
  echo "  could not read vm_size/node_count from terraform.tfvars"
  echo "  fixed overhead (load balancer, IP, disks) is ~\$0.88/day regardless"
fi

cat <<'EOF'

This bills for every hour it exists, whether or not you are using it.

  ! On a free-credit subscription the spending limit is what makes a forgotten
    cluster harmless. After upgrading to pay-as-you-go that guard is gone and
    budgets only ALERT, they do not block. Know which side of that line you
    are on before you walk away from a running cluster.

EOF

read -r -p "Proceed? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted."; exit 1; }

echo "==> terraform init"
terraform init "${INIT_ARGS[@]}"

echo "==> terraform validate"
terraform validate

echo "==> terraform plan"
terraform plan -input=false -out=tfplan

# --- Policy pre-flight -------------------------------------------------------
#
# Predict Azure Policy denials here, rather than discovering them as a 403
# partway through the apply with half the stack created. If something will be
# denied, explain it in English and offer a time-boxed exemption.
#
# GRANTED_EXEMPTION is revoked on exit by the trap below, whatever happens.

GRANTED_EXEMPTION=""
POLICY_RG="$(terraform output -raw resource_group_name 2>/dev/null \
  || grep -oP '^\s*resource_group_name\s*=\s*"\K[^"]+' terraform.tfvars 2>/dev/null \
  || echo '')"

cleanup_exemption() {
  if [[ -n "${GRANTED_EXEMPTION}" ]]; then
    echo
    echo "==> closing the temporary exemption"
    "${REPO_ROOT}/scripts/revoke-exemption.sh" "${POLICY_RG}" "${GRANTED_EXEMPTION}" || {
      echo "WARNING: could not revoke ${GRANTED_EXEMPTION}. It expires on its own," >&2
      echo "         but close it by hand if you can:" >&2
      echo "         ./scripts/revoke-exemption.sh ${POLICY_RG} ${GRANTED_EXEMPTION}" >&2
    }
    GRANTED_EXEMPTION=""
  fi
}
trap cleanup_exemption EXIT

if [[ -z "${POLICY_RG}" ]]; then
  # Never fail open in silence. A skipped pre-flight is a missing guardrail,
  # and the user has to know it is missing.
  echo
  echo "  ! Could not determine the resource group, so the policy pre-flight"
  echo "    was SKIPPED. A denial will surface as a 403 during apply instead."
  echo
else
  terraform show -json tfplan > tfplan.json 2>/dev/null || true

  if [[ -s tfplan.json ]]; then
    DENIALS="$("${REPO_ROOT}/scripts/preflight-policy.sh" "${POLICY_RG}" tfplan.json || true)"
    rm -f tfplan.json

    if [[ -n "${DENIALS}" ]]; then
      echo
      echo "  ─────────────────────────────────────────────────────────────────"
      echo "  BLOCKED BY POLICY — this apply will fail as written."
      echo

      ASSIGNMENTS=""
      while IFS=$'\t' read -r address aztype assignment reason; do
        [[ -z "${address}" ]] && continue
        printf '    %s\n' "${address}"
        printf '      type        %s\n' "${aztype}"
        printf '      blocked by  %s\n' "${assignment}"
        printf '      because     %s\n\n' "${reason}"
        ASSIGNMENTS+="${assignment}"$'\n'
      done <<<"${DENIALS}"

      ASSIGNMENTS="$(sort -u <<<"${ASSIGNMENTS}" | grep -v '^$' || true)"

      cat <<'EOF'
  This is an Azure Policy assignment doing its job, not a bug. Someone decided
  this resource class should not be created here without a human saying so.

  You can grant a temporary exemption, scoped to this resource group and
  revoked as soon as this apply finishes. Two things to understand first:

    * An exemption suspends EVERYTHING that assignment denies for the window,
      not only the resource above.
    * Resources created during the window keep existing, and keep billing,
      after it closes. This grants permission to create; it grants no promise
      to clean up.

EOF
      echo "  ─────────────────────────────────────────────────────────────────"
      echo

      if [[ ! -t 0 ]]; then
        echo "Not an interactive terminal — refusing to self-elevate." >&2
        echo "Run this from a terminal, or grant the exemption yourself:" >&2
        while read -r a; do
          [[ -n "${a}" ]] && echo "  ./scripts/grant-exemption.sh ${POLICY_RG} ${a} 60 \"reason\"" >&2
        done <<<"${ASSIGNMENTS}"
        exit 1
      fi

      ASSIGNMENT_COUNT="$(grep -c . <<<"${ASSIGNMENTS}" || echo 0)"
      if ((ASSIGNMENT_COUNT != 1)); then
        echo "More than one assignment is blocking this. Grant them by hand," >&2
        echo "one at a time, so each decision is made on its own merits:" >&2
        while read -r a; do
          [[ -n "${a}" ]] && echo "  ./scripts/grant-exemption.sh ${POLICY_RG} ${a} 60 \"reason\"" >&2
        done <<<"${ASSIGNMENTS}"
        exit 1
      fi

      BLOCKING="${ASSIGNMENTS}"
      read -r -p "Grant a 60-minute exemption for '${BLOCKING}'? [y/N] " reply
      if [[ "${reply}" != "y" && "${reply}" != "Y" ]]; then
        echo "Aborted. Nothing was created and no policy was changed."
        exit 1
      fi

      # grant-exemption.sh does its own typed confirmation and refuses to run
      # as a service principal. Its last line of stdout is the exemption name.
      GRANT_OUT="$("${REPO_ROOT}/scripts/grant-exemption.sh" \
        "${POLICY_RG}" "${BLOCKING}" 60 \
        "temporary elevation for apply of ${STACK}" | tee /dev/tty)" || {
        echo "Exemption was not granted. Nothing was created." >&2
        exit 1
      }
      GRANTED_EXEMPTION="$(tail -1 <<<"${GRANT_OUT}")"

      echo
      echo "Waiting 60s for policy propagation..."
      sleep 60
    fi
  else
    rm -f tfplan.json
  fi
fi
# --- end policy pre-flight ---------------------------------------------------

read -r -p "Apply this plan? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted. Plan left at ${STACK_DIR}/tfplan"; exit 1; }

echo "==> terraform apply"
terraform apply -input=false tfplan
rm -f tfplan

CLUSTER="$(terraform output -raw cluster_name 2>/dev/null || echo '')"
RG="$(terraform output -raw resource_group_name 2>/dev/null || echo '')"

if [[ -n "${CLUSTER}" && -n "${RG}" ]]; then
  echo "==> fetching kubeconfig"
  az aks get-credentials --resource-group "${RG}" --name "${CLUSTER}" --overwrite-existing
  kubectl get nodes
fi

DEADLINE="$(terraform output -raw teardown_deadline 2>/dev/null || echo '')"
if [[ -n "${DEADLINE}" ]]; then
  echo
  echo "Teardown deadline: ${DEADLINE}   ->   ./scripts/destroy.sh ${STACK}"
fi
