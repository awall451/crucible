#!/usr/bin/env bash
#
# DESTROYS A STACK.
#
#   ./scripts/destroy.sh <stack-dir>
#   ./scripts/destroy.sh stacks/lab-aks
#
# Deletes every resource the stack manages. For an AKS stack that is the
# cluster, its nodes, disks, load balancer, public IP, and virtual network.
# Anything running on the cluster and any data on it is gone permanently and is
# not recoverable.
#
# Requires typing the resource group name to confirm.
#
# What this does NOT delete: the resource group itself, the Terraform state
# storage account, and any identity or policy assignments. Those are left in
# place so the stack can be rebuilt.
#
# Run this as yourself. Destructive operations are warded away from agents.

set -euo pipefail

STACK="${1:?usage: $0 <stack-dir>   e.g. $0 stacks/lab-aks}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

require_tools terraform az || exit 1
require_azure_login || exit 1
require_human "Destroying infrastructure" || exit 1

STACK_DIR="$(cd "${REPO_ROOT}/${STACK}" 2>/dev/null && pwd)" || {
  echo "No such stack: ${STACK}"
  exit 1
}

cd "${STACK_DIR}"

INIT_ARGS=(-input=false)
[[ -f backend.hcl ]] && INIT_ARGS+=(-backend-config=backend.hcl)

terraform init "${INIT_ARGS[@]}" >/dev/null

RG="$(terraform output -raw resource_group_name 2>/dev/null || echo '')"
if [[ -z "${RG}" ]]; then
  echo "No state found for ${STACK}. Either it is already destroyed, or the backend is misconfigured."
  exit 1
fi

echo
echo "About to destroy everything in stack ${STACK}, resource group ${RG}:"
echo
terraform plan -destroy -input=false | tail -n 40
echo
echo "This is permanent. Cluster contents cannot be recovered."
echo
read -r -p "Type the resource group name to confirm (${RG}): " confirm

if [[ "${confirm}" != "${RG}" ]]; then
  echo "Names do not match. Aborted. Nothing was destroyed."
  exit 1
fi

terraform destroy -input=false -auto-approve

echo
echo "==> verifying the resource group is empty"
REMAINING="$(az resource list --resource-group "${RG}" --query 'length(@)' -o tsv 2>/dev/null || echo 'unknown')"

if [[ "${REMAINING}" == "0" ]]; then
  echo "Resource group ${RG} is empty. Nothing further is billing in it."
elif [[ "${REMAINING}" == "unknown" ]]; then
  echo "Could not query ${RG}. Check the portal by hand before you walk away."
else
  echo
  echo "WARNING: ${REMAINING} resource(s) still present in ${RG}. These are still billing."
  az resource list --resource-group "${RG}" -o table
  echo
  echo "Resources created outside Terraform state are not removed by destroy and"
  echo "must be deleted explicitly. Investigate before leaving this."
fi
