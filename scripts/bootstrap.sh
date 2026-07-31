#!/usr/bin/env bash
#
# One-time bootstrap for an engagement. RUN THIS AS YOURSELF, NOT AS AN AGENT.
#
#   ./scripts/bootstrap.sh <client> [location]
#   ./scripts/bootstrap.sh acme eastus2
#
# Creates the Terraform state backend in its own resource group, deliberately
# separate from any workload group. If state lived inside the group it
# describes, destroying that group would destroy the state file, leaving
# orphaned resources that keep billing and cannot be cleanly destroyed.
#
# Registers the resource providers AKS needs. Provider registration is
# subscription-scoped and therefore outside a warded agent's reach; skipping it
# surfaces much later as a misleading SubscriptionNotFound.
#
# Prints, rather than runs, the identity/policy/budget steps. Those are
# privileged operations an agent must never perform.
#
# Cost of what this creates: a Standard_LRS storage account holding a few
# hundred kilobytes of state. Under $0.10/month. It is intended to outlive
# every stack and should not be deleted.

set -euo pipefail

CLIENT="${1:?usage: $0 <client> [location]   e.g. $0 acme eastus2}"
LOCATION="${2:-eastus2}"

if ! [[ "${CLIENT}" =~ ^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$ ]]; then
  echo "client must be 3-24 characters, lowercase alphanumeric or hyphen."
  exit 1
fi

STATE_RG="${STATE_RG:-rg-${CLIENT}-tfstate}"
# Storage account names are globally unique, 3-24 chars, lowercase alphanumeric.
STATE_SA="${STATE_SA:-st$(echo "${CLIENT}" | tr -d '-')tfstate}"
STATE_CONTAINER="${STATE_CONTAINER:-tfstate}"
WORKLOAD_RG="${WORKLOAD_RG:-rg-${CLIENT}-lab}"

if (( ${#STATE_SA} > 24 )); then
  echo "Derived storage account name '${STATE_SA}' exceeds 24 characters."
  echo "Set STATE_SA explicitly to something shorter."
  exit 1
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

BACKEND_FILE="${REPO_ROOT}/stacks/lab-aks/backend.hcl"

require_tools az terraform || exit 1
require_azure_login || exit 1

SUBSCRIPTION_ID="$(az account show --query id -o tsv)"
ACCOUNT_NAME="$(az account show --query user.name -o tsv)"
ACCOUNT_TYPE="$(az account show --query user.type -o tsv)"

cat <<EOF

Bootstrap plan
  subscription    ${SUBSCRIPTION_ID}
  signed in as    ${ACCOUNT_NAME} (${ACCOUNT_TYPE})
  client          ${CLIENT}
  state group     ${STATE_RG}          (created, permanent)
  state account   ${STATE_SA}          (created, permanent, <\$0.10/mo)
  state container ${STATE_CONTAINER}
  location        ${LOCATION}

EOF

if [[ "${ACCOUNT_TYPE}" == "servicePrincipal" ]]; then
  cat <<'EOF'
Refusing to continue: you are signed in as a service principal.

This script creates resource groups and registers resource providers, neither
of which a warded agent identity is permitted to do. Sign in as yourself:

    az login

EOF
  exit 1
fi

read -r -p "Proceed? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted."; exit 1; }

echo "==> registering resource providers (subscription-scoped)"
for ns in Microsoft.ContainerService Microsoft.Compute Microsoft.Network Microsoft.OperationalInsights Microsoft.Storage; do
  echo "    ${ns}"
  az provider register --namespace "${ns}" --wait --output none
done

echo "==> resource group ${STATE_RG}"
az group create \
  --name "${STATE_RG}" \
  --location "${LOCATION}" \
  --tags "client=${CLIENT}" workload=tfstate lifecycle=permanent \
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
    --tags "client=${CLIENT}" workload=tfstate lifecycle=permanent \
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

The remaining steps are privileged and are performed by a human. Using the
wards scripts (https://github.com/awall451/wards):

  # 1. Workload resource group + an agent identity scoped to it
  ./azure/rbac/create-agent-identity.sh ${WORKLOAD_RG} ${LOCATION}

  # 2. Region and VM SKU guardrails.
  #    Note: the allowed-SKU policy does NOT constrain AKS node pools -- those
  #    scale sets live in a separate, unwarded node resource group. It governs
  #    standalone VMs and scale sets only.
  ./azure/policy/assign-policies.sh ${WORKLOAD_RG}

  # 3. Budget -- PAY-AS-YOU-GO SUBSCRIPTIONS ONLY.
  #    On a free-credit subscription, skip this. The spending limit is the
  #    stronger guard: it stops charges outright, where a budget only alerts.
  #    Create the budget at the moment you upgrade to pay-as-you-go, because
  #    the spending limit disappears on upgrade.
  ./azure/budgets/create-budget.sh ${WORKLOAD_RG} <monthly-usd> <alert-email>

EOF

TFVARS="${REPO_ROOT}/stacks/lab-aks/terraform.tfvars"
if [[ -f "${TFVARS}" ]]; then
  cat <<EOF
Then:

  # stacks/lab-aks/terraform.tfvars already exists -- do NOT copy over it.
  \${EDITOR:-vi} stacks/lab-aks/terraform.tfvars   # review, if you like
  ./scripts/apply.sh stacks/lab-aks

EOF
else
  cat <<EOF
Then:

  cp stacks/lab-aks/terraform.tfvars.example stacks/lab-aks/terraform.tfvars
  \${EDITOR:-vi} stacks/lab-aks/terraform.tfvars
  ./scripts/apply.sh stacks/lab-aks

EOF
fi
