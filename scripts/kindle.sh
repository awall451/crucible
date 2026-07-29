#!/usr/bin/env bash
#
# Light the crucible: init, plan, and apply the lab-aks stack.
#
# Creates billable resources. The estimate is printed and confirmed before
# anything is applied. Run scripts/bootstrap.sh first.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STACK_DIR="${REPO_ROOT}/stacks/lab-aks"

cd "${STACK_DIR}"

[[ -f backend.hcl ]] || { echo "Missing backend.hcl. Run scripts/bootstrap.sh first."; exit 1; }
[[ -f terraform.tfvars ]] || {
  echo "Missing terraform.tfvars. Copy terraform.tfvars.example and fill it in."
  exit 1
}

cat <<'EOF'

Cost estimate, eastus2 pay-as-you-go, 2 x Standard_B2s. Estimates, not quotes.

  2 x Standard_B2s nodes    ~$0.083/hr   ~$2.00/day
  Standard load balancer    ~$0.025/hr   ~$0.60/day
  1 x standard public IP    ~$0.005/hr   ~$0.12/day
  2 x 32 GiB managed disk                ~$0.16/day
  AKS control plane (Free tier)            $0.00
                                        ------------
                                        ~$2.88/day
                                        ~$86/month

Egress and blob transactions are extra but negligible at lab volume.

This bills for every hour it exists, whether or not you are using it.
EOF

read -r -p "Proceed? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted."; exit 1; }

echo "==> terraform init"
terraform init -backend-config=backend.hcl -input=false

echo "==> terraform fmt check"
terraform fmt -check -recursive "${REPO_ROOT}" || {
  echo "Formatting drift. Run: terraform fmt -recursive ${REPO_ROOT}"
  exit 1
}

echo "==> terraform validate"
terraform validate

echo "==> terraform plan"
terraform plan -input=false -out=tfplan

read -r -p "Apply this plan? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted. Plan left at ${STACK_DIR}/tfplan"; exit 1; }

echo "==> terraform apply"
terraform apply -input=false tfplan
rm -f tfplan

CLUSTER="$(terraform output -raw cluster_name)"
RG="$(terraform output -raw resource_group_name)"
DEADLINE="$(terraform output -raw teardown_deadline)"

echo "==> fetching kubeconfig"
az aks get-credentials --resource-group "${RG}" --name "${CLUSTER}" --overwrite-existing

kubectl get nodes

cat <<EOF

Cluster up. Next: ./scripts/install-argocd.sh

Destroy on or before ${DEADLINE} with ./scripts/quench.sh
EOF
