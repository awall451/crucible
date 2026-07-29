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

The root Application tracks gitops/apps on the GitHub mirror. If that remote is
private or does not exist yet, the root app will show as Unknown until the repo
is pushed and reachable.
EOF
