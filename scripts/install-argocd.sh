#!/usr/bin/env bash
#
# Install ArgoCD and hand it the app-of-apps root. After this runs, the cluster
# reconciles itself from Git and nothing else should be applied by hand.
#
# The root Application tracks a public repository, so ArgoCD pulls anonymously
# and no git credential is stored in the cluster. Pointing it at a private repo
# instead would require an SSH key or token held as an ArgoCD repository
# secret, readable by anyone with read access to the argocd namespace.
#
# Adds no Azure cost: everything here is ClusterIP, no extra load balancer.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CHART_VERSION="${CHART_VERSION:-7.7.11}"
NAMESPACE="${NAMESPACE:-argocd}"
ROOT_APP="${ROOT_APP:-${REPO_ROOT}/gitops/apps/root-app.yaml}"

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
kubectl apply -f "${ROOT_APP}"

PASSWORD="$(kubectl -n "${NAMESPACE}" get secret argocd-initial-admin-secret \
  -o jsonpath='{.data.password}' 2>/dev/null | base64 -d || echo '<already rotated>')"

cat <<EOF

ArgoCD installed.

  kubectl -n ${NAMESPACE} port-forward svc/argocd-server 8080:443
  open http://localhost:8080

  username  admin
  password  ${PASSWORD}

Rotate that password, or delete the argocd-initial-admin-secret once you have
set your own. It is stored in plaintext in the cluster until you do.

The root Application tracks gitops/apps in the repository named by
${ROOT_APP##*/}. If it shows as Unknown, confirm that repoURL is reachable
from inside the cluster.
EOF
