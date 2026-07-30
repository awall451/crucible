#!/usr/bin/env bash
#
# Install ArgoCD and hand it the app-of-apps root. After this runs, the cluster
# reconciles itself from Git and nothing else should be applied by hand.
#
# Adds no Azure cost: everything here is ClusterIP, no extra load balancer.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHART_VERSION="${CHART_VERSION:-7.7.11}"
NAMESPACE=argocd

echo "==> context: $(kubectl config current-context)"
read -r -p "Install ArgoCD into this cluster? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted."; exit 1; }

echo "==> helm repo"
helm repo add argo https://argoproj.github.io/argo-helm --force-update
helm repo update argo

echo "==> installing argo-cd ${CHART_VERSION}"
helm upgrade --install argocd argo/argo-cd \
  --namespace "${NAMESPACE}" \
  --create-namespace \
  --version "${CHART_VERSION}" \
  --values "${REPO_ROOT}/gitops/bootstrap/argocd-values.yaml" \
  --wait \
  --timeout 10m

# The root app points at a private Azure DevOps repo, so the credential has to
# exist before the Application does. Applying the root app first just produces
# a repository-not-accessible error that looks like a config problem.
if ! kubectl -n "${NAMESPACE}" get secret repo-crucible >/dev/null 2>&1; then
  cat <<'EOF'

No repository credential found in the cluster.

The root Application tracks a private Azure DevOps repo and cannot sync
without an SSH key. Run this first, then re-run this script:

    ./scripts/argocd-repo-secret.sh

EOF
  exit 1
fi

echo "==> applying app-of-apps root"
kubectl apply -f "${REPO_ROOT}/gitops/apps/root-app.yaml"

PASSWORD="$(kubectl -n "${NAMESPACE}" get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' 2>/dev/null | base64 -d || echo '<already rotated>')"

cat <<EOF

ArgoCD installed.

  kubectl -n ${NAMESPACE} port-forward svc/argocd-server 8080:443
  open http://localhost:8080

  username  admin
  password  ${PASSWORD}

The root Application tracks gitops/apps on the Azure DevOps remote, using the
SSH key in the repo-crucible secret. If it shows as Unknown, check that the
repoURL and the secret's url match exactly:

  kubectl -n ${NAMESPACE} get secret repo-crucible -o jsonpath='{.data.url}' | base64 -d
EOF
