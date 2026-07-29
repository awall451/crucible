#!/usr/bin/env bash
#
# DESTROYS THE LAB. This deletes the AKS cluster, its nodes, disks, load
# balancer, public IP, and virtual network. Anything running on the cluster and
# any data on it is gone permanently and is not recoverable.
#
# Requires typing the resource group name to confirm.
#
# What this does NOT delete: the lab resource group itself, the Terraform state
# storage account, and the wards identity and policy assignments. Those are
# deliberately left in place so the lab can be rebuilt.
#
# Run this as yourself. Destructive operations are warded away from the agent.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STACK_DIR="${REPO_ROOT}/stacks/lab-aks"

cd "${STACK_DIR}"

[[ -f backend.hcl ]] || { echo "Missing backend.hcl. Nothing to destroy from here."; exit 1; }

terraform init -backend-config=backend.hcl -input=false >/dev/null

RG="$(terraform output -raw resource_group_name 2>/dev/null || echo '')"
if [[ -z "${RG}" ]]; then
  echo "No state found. Either the lab is already destroyed, or the backend is misconfigured."
  exit 1
fi

echo
echo "About to destroy everything in the lab-aks stack, in resource group ${RG}:"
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
  echo "Investigate before leaving this. Resources outside Terraform state will not"
  echo "be removed by destroy and must be deleted explicitly."
fi
