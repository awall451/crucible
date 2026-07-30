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

cat <<'EOF'

Cost estimate, eastus2 pay-as-you-go, defaults of 2 x Standard_B2s.
Estimates, not quotes.

  2 x Standard_B2s nodes    ~$0.083/hr   ~$2.00/day
  Standard load balancer    ~$0.025/hr   ~$0.60/day
  1 x standard public IP    ~$0.005/hr   ~$0.12/day
  2 x 32 GiB managed disk                ~$0.16/day
  AKS control plane (Free tier)            $0.00
                                        ------------
                                        ~$2.88/day
                                        ~$86/month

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
