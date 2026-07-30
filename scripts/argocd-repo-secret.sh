#!/usr/bin/env bash
#
# Give ArgoCD read access to the private Azure DevOps repo.
#
# Generates a dedicated RSA keypair if one does not exist, stores the private
# half as an ArgoCD repository secret, and prints the public half for you to
# register in Azure DevOps.
#
# Two things worth understanding before running this:
#
#   1. Azure DevOps has no repo-scoped deploy keys. An SSH public key is
#      registered against a USER ACCOUNT and grants that account's full code
#      access across the organization. This key is not scoped to one repo.
#      Anyone who can read secrets in the argocd namespace can read this key
#      and reach every repo the registering account can reach.
#
#   2. The organization is RSA-only. ed25519 keys are rejected, which is why
#      this generates RSA-4096.
#
# Read-only access is all ArgoCD needs. It never pushes.

set -euo pipefail

REPO_URL="${REPO_URL:-git@ssh.dev.azure.com:v3/sigilworks/grimoire/crucible}"
KEY_PATH="${KEY_PATH:-${HOME}/.ssh/sigilworks/id_rsa_ado_argocd}"
SECRET_NAME="${SECRET_NAME:-repo-crucible}"
NAMESPACE="${NAMESPACE:-argocd}"

if [[ ! -f "${KEY_PATH}" ]]; then
  echo "==> generating RSA-4096 keypair at ${KEY_PATH}"
  mkdir -p "$(dirname "${KEY_PATH}")"
  chmod 700 "$(dirname "${KEY_PATH}")"
  ssh-keygen -t rsa -b 4096 -N '' -C "argocd@crucible" -f "${KEY_PATH}"
else
  echo "==> reusing existing key at ${KEY_PATH}"
fi

cat <<EOF

Register this public key in Azure DevOps before continuing:

  https://dev.azure.com/sigilworks/_usersSettings/keys  ->  New Key

$(cat "${KEY_PATH}.pub")

EOF

read -r -p "Public key registered in ADO? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted. Nothing was created in the cluster."; exit 1; }

echo "==> verifying the key can reach the repo"
if GIT_SSH_COMMAND="ssh -i ${KEY_PATH} -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new" \
   git ls-remote "${REPO_URL}" >/dev/null 2>&1; then
  echo "    ok"
else
  cat <<EOF
    FAILED. The key cannot read ${REPO_URL}.

    Common causes: the key is not yet registered or has not propagated; the
    local SSH client refuses ssh-rsa (SHA-1) signatures, which needs
    'PubkeyAcceptedAlgorithms +ssh-rsa' in ~/.ssh/config for this host.

    Fix this before creating the cluster secret, or ArgoCD will fail the same
    way with a less obvious error.
EOF
  exit 1
fi

echo "==> context: $(kubectl config current-context)"
read -r -p "Create the repository secret in this cluster? [y/N] " reply
[[ "${reply}" == "y" || "${reply}" == "Y" ]] || { echo "Aborted."; exit 1; }

kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

# Built via kubectl create --dry-run so the private key never appears in an
# argument list or in shell history.
kubectl create secret generic "${SECRET_NAME}" \
  --namespace "${NAMESPACE}" \
  --from-literal=type=git \
  --from-literal=url="${REPO_URL}" \
  --from-file=sshPrivateKey="${KEY_PATH}" \
  --dry-run=client -o yaml \
  | kubectl label --local -f - argocd.argoproj.io/secret-type=repository -o yaml \
  | kubectl apply -f -

echo
echo "==> confirming ArgoCD ships a known_hosts entry for ssh.dev.azure.com"
if kubectl -n "${NAMESPACE}" get configmap argocd-ssh-known-hosts-cm \
     -o jsonpath='{.data.ssh_known_hosts}' 2>/dev/null | grep -q 'ssh\.dev\.azure\.com'; then
  echo "    present"
else
  echo "    MISSING. ArgoCD will refuse the host key. Add it with:"
  echo "      ssh-keyscan ssh.dev.azure.com"
  echo "    then append the output to the ssh_known_hosts key of that ConfigMap."
fi

cat <<EOF

Repository secret ${SECRET_NAME} created in namespace ${NAMESPACE}.

The url in the secret must match the repoURL in gitops/apps/root-app.yaml
exactly. Both are currently:

  ${REPO_URL}

EOF
