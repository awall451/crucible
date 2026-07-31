#!/usr/bin/env bash
#
# Shared preconditions. Sourced, not executed.
#
# The point of these is that a missing tool or an unauthenticated kubectl
# should fail immediately with an instruction, rather than half-way through
# with a stack trace -- or worse, silently, by skipping a check that was
# supposed to be protecting you.

# require_cmd <command> <what it is> [install hint]
require_cmd() {
  local cmd="$1" what="$2" hint="${3:-}"
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "Missing required tool: ${cmd} (${what})" >&2
    [[ -n "${hint}" ]] && echo "  install: ${hint}" >&2
    return 1
  fi
  return 0
}

# require_tools <name>...  -- checks a known set, reports every miss at once
require_tools() {
  local missing=0 t
  for t in "$@"; do
    case "${t}" in
    az) require_cmd az "Azure CLI" "https://learn.microsoft.com/cli/azure/install-azure-cli" || missing=1 ;;
    terraform) require_cmd terraform "Terraform >= 1.9" "https://developer.hashicorp.com/terraform/install" || missing=1 ;;
    kubectl) require_cmd kubectl "Kubernetes CLI" "az aks install-cli" || missing=1 ;;
    helm) require_cmd helm "Helm 3" "https://helm.sh/docs/intro/install/" || missing=1 ;;
    jq) require_cmd jq "JSON processor" "your package manager, e.g. pacman -S jq / apt install jq" || missing=1 ;;
    curl) require_cmd curl "HTTP client" "your package manager" || missing=1 ;;
    *) require_cmd "${t}" "${t}" || missing=1 ;;
    esac
  done
  ((missing == 0)) || {
    echo >&2
    echo "Install the tools above and run this again." >&2
    return 1
  }
}

# require_azure_login -- an authenticated az, of any identity type
require_azure_login() {
  if ! az account show --output none 2>/dev/null; then
    cat <<'EOF' >&2
Not signed in to Azure.

    az login

If you use an isolated profile for agent work, set AZURE_CONFIG_DIR first.
EOF
    return 1
  fi
}

# require_human -- refuse to proceed as a service principal
#
# Used for operations that are authorisation decisions or privileged
# operations: creating resource groups, granting policy exemptions, destroying
# infrastructure.
require_human() {
  local why="${1:-This operation}"
  local kind
  kind="$(az account show --query user.type -o tsv 2>/dev/null || echo unknown)"
  if [[ "${kind}" == "servicePrincipal" ]]; then
    cat <<EOF >&2

Refusing to continue: signed in as a service principal.

${why} belongs to a human. Run it yourself, signed in as yourself:

    az login

EOF
    return 1
  fi
}

# require_cluster -- kubectl exists AND can actually reach a cluster
#
# 'kubectl config current-context' succeeding proves only that a kubeconfig
# entry exists. It says nothing about whether the credentials work or the API
# server is reachable, which is the failure people actually hit.
require_cluster() {
  require_tools kubectl || return 1

  if ! kubectl config current-context >/dev/null 2>&1; then
    cat <<'EOF' >&2
No kubectl context is configured.

Fetch credentials for your cluster first:

    az aks get-credentials --resource-group <resource-group> --name <cluster-name>

List clusters you can see with:

    az aks list --query '[].{name:name, rg:resourceGroup}' -o table
EOF
    return 1
  fi

  local ctx
  ctx="$(kubectl config current-context)"

  if ! kubectl version -o json >/dev/null 2>&1; then
    cat <<EOF >&2
kubectl context '${ctx}' exists, but the cluster is not reachable.

Common causes: expired or missing credentials, the cluster was destroyed, or
the context points somewhere else entirely. Re-fetch credentials:

    az aks get-credentials --resource-group <resource-group> --name <cluster-name> --overwrite-existing

EOF
    return 1
  fi

  echo "${ctx}"
}
