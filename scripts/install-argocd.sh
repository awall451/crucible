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
# shellcheck source=scripts/lib/common.sh
source "${REPO_ROOT}/scripts/lib/common.sh"

CHART_VERSION="${CHART_VERSION:-7.7.11}"
NAMESPACE="${NAMESPACE:-argocd}"
ROOT_APP="${ROOT_APP:-${REPO_ROOT}/gitops/apps/root-app.yaml}"

require_tools kubectl helm || exit 1

# Proves credentials work and the API server answers, not merely that a
# kubeconfig entry exists.
CONTEXT="$(require_cluster)" || exit 1

echo "==> cluster: ${CONTEXT}"
kubectl get nodes -o custom-columns='NAME:.metadata.name,STATUS:.status.conditions[-1].type,SKU:.metadata.labels.node\.kubernetes\.io/instance-type' 2>/dev/null || true
echo
echo "Everything below is installed into the cluster above. If that is the"
echo "wrong one, switch context first: kubectl config use-context <name>"
read -r -p "Install ArgoCD here? [y/N] " reply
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

cat <<EOF

ArgoCD installed.

  kubectl -n ${NAMESPACE} port-forward svc/argocd-server 8080:443
  open http://localhost:8080

  username  admin
  password  kubectl -n ${NAMESPACE} get secret argocd-initial-admin-secret \\
              -o jsonpath='{.data.password}' | base64 -d; echo

The password is deliberately NOT printed here. It is cluster-admin for this
UI, and anything printed to a terminal ends up in scrollback, screenshots and
pasted logs. Fetch it with the command above when you need it.

Set your own password, then delete the initial secret -- it holds the
generated one in plaintext until you do:

  kubectl -n ${NAMESPACE} delete secret argocd-initial-admin-secret

The root Application tracks gitops/apps in the repository named by
${ROOT_APP##*/}. If it shows as Unknown, confirm that repoURL is reachable
from inside the cluster.
EOF
