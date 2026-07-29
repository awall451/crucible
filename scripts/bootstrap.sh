#!/usr/bin/env bash
#
# One-time bootstrap. RUN THIS AS YOURSELF, NOT AS THE AGENT.
#
# Creates the Terraform state backend in its own resource group, deliberately
# separate from any lab group. If state lived inside the lab group, destroying
# the lab would destroy the state file describing it, leaving orphaned
# resources that keep billing and cannot be cleanly destroyed.
#
# The lab resource group, the scoped agent identity, the Azure Policy
# assignments and the budget are all created by the wards scripts; this script
# prints those commands at the end rather than running them, because they are
# identity and policy operations the agent must never perform.
#
# Cost of what this script creates: a Standard_LRS storage account holding a
# few hundred kilobytes of state. Under $0.10/month. It is intended to outlive
# every lab and should not be deleted.

set -euo pipefail

STATE_RG="${STATE_RG:-rg-sigilworks-tfstate}"
STATE_SA="${STATE_SA:-stsigilworkstfstate}"
STATE_CONTAINER="${STATE_CONTAINER:-tfstate}"
LOCATION="${LOCATION:-eastus2}"
LAB_RG="${LAB_RG:-rg-sigilworks-lab}"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BACKEND_FILE="${REPO_ROOT}/stacks/lab-aks/backend.hcl"

SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
ACCOUNT_NAME="$(az account show --query user.name -o tsv)"
ACCOUNT_TYPE="$(az account show --query user.type -o tsv)"

cat <<EOF

Bootstrap plan
  subscription    ${SUBSCRIPTION_ID}
  signed in as    ${ACCOUNT_NAME} (${ACCOUNT_TYPE})
  state group     ${STATE_RG}          (created, permanent)
  state account   ${STATE_SA}          (created, permanent, <\$0.10/mo)
  state container ${STATE_CONTAINER}
  location        ${LOCATION}

EOF

if [[ "${ACCOUNT_TYPE}" == "servicePrincipal" ]]; then
  cat <<'EOF'
Refusing to continue: you are signed in as a service principal.

This script creates resource groups, which the warded agent identity is not
permitted to do. Sign in as yourself first:

    az login
    AZURE_CONFIG_DIR=~/.azure az account show

EOF
  exit 1
fi

read -r -p "Proceed? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted."; exit 1; }

echo "==> resource group ${STATE_RG}"
az group create \
  --name "${STATE_RG}" \
  --location "${LOCATION}" \
  --tags client=sigilworks workload=tfstate lifecycle=permanent \
  --output none

echo "==> storage account ${STATE_SA}"
if ! az storage account show --name "${STATE_SA}" --resource-group "${STATE_RG}" --output none 2>/dev/null; then
  az storage account create \
    --name "${STATE_SA}" \
    --resource-group "${STATE_RG}" \
    --location "${LOCATION}" \
    --sku Standard_LRS \
    --kind StorageV2 \
    --min-tls-version TLS1_2 \
    --allow-blob-public-access false \
    --allow-shared-key-access true \
    --tags client=sigilworks workload=tfstate lifecycle=permanent \
    --output none
fi

echo "==> blob versioning + 30-day soft delete (state file recovery)"
az storage account blob-service-properties update \
  --account-name "${STATE_SA}" \
  --resource-group "${STATE_RG}" \
  --enable-versioning true \
  --enable-delete-retention true \
  --delete-retention-days 30 \
  --output none

echo "==> container ${STATE_CONTAINER}"
az storage container create \
  --name "${STATE_CONTAINER}" \
  --account-name "${STATE_SA}" \
  --auth-mode login \
  --output none

echo "==> writing ${BACKEND_FILE}"
cat > "${BACKEND_FILE}" <<EOF
resource_group_name  = "${STATE_RG}"
storage_account_name = "${STATE_SA}"
container_name       = "${STATE_CONTAINER}"
key                  = "lab-aks.tfstate"
EOF

cat <<EOF

State backend ready.

Remaining steps are warded operations. Run them yourself from the wards repo
(~/sigilworks/wards); the agent is not permitted to perform them:

  cd ~/sigilworks/wards

  # 1. Lab resource group + agent identity scoped to it
  ./azure/rbac/create-agent-identity.sh ${LAB_RG} ${LOCATION}

  # 2. Region and VM SKU guardrails. Standard_B2s is in the default SKU list;
  #    if you change vm_size in the stack, widen this list to match or the
  #    apply fails with RequestDisallowedByPolicy.
  ./azure/policy/assign-policies.sh ${LAB_RG}

  # 3. Budget. Set it below what you are willing to lose, not at it.
  ./azure/budgets/create-budget.sh ${LAB_RG} 120

Then, as the agent or as yourself:

  ./scripts/kindle.sh

EOF
