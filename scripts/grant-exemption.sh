#!/usr/bin/env bash
#
# Grant a TIME-BOXED Azure Policy exemption, then revoke it.
#
#   ./scripts/grant-exemption.sh <resource-group> <assignment-name> <minutes> "<reason>"
#   ./scripts/revoke-exemption.sh <resource-group> <exemption-name>
#
# This is a deliberate hole in a guardrail. It exists so a blocked operation can
# be authorised by a human in the moment rather than by permanently widening a
# policy — a permanent widening is the failure mode this prevents.
#
# Read this before using it:
#
#   * An exemption suspends the ENTIRE assignment for the scope, not just the
#     one resource that was denied. Exempting a denied-types assignment to
#     create an AKS cluster also permits every other type that assignment
#     denies, for the duration. Keep the window short.
#
#   * Expiry stops future CREATIONS. It does not delete anything created while
#     the exemption was open, and it does not stop those resources billing.
#
#   * A human runs this. It refuses to run as a service principal; the ward
#     hook independently blocks agents from policy writes.
#
# Everything here is free: policy exemptions carry no cost.

set -euo pipefail

RG="${1:?usage: $0 <resource-group> <assignment-name> <minutes> \"<reason>\"}"
ASSIGNMENT="${2:?usage: $0 <resource-group> <assignment-name> <minutes> \"<reason>\"}"
MINUTES="${3:?usage: $0 <resource-group> <assignment-name> <minutes> \"<reason>\"}"
REASON="${4:?usage: $0 <resource-group> <assignment-name> <minutes> \"<reason>\"}"

AUDIT_LOG="${WARDS_AUDIT_LOG:-${HOME}/.wards/audit.log}"

if ! [[ "${MINUTES}" =~ ^[0-9]+$ ]] || ((MINUTES < 1)) || ((MINUTES > 480)); then
  echo "minutes must be an integer between 1 and 480 (8 hours)." >&2
  exit 1
fi

ACCOUNT_TYPE="$(az account show --query user.type -o tsv 2>/dev/null || echo unknown)"
if [[ "${ACCOUNT_TYPE}" == "servicePrincipal" ]]; then
  cat <<'EOF' >&2
Refusing to continue: signed in as a service principal.

Granting a policy exemption is an authorisation decision and belongs to a
human. Run this yourself, in your own shell, signed in as yourself.
EOF
  exit 1
fi

RG_ID="$(az group show --name "${RG}" --query id -o tsv)"
ASSIGNMENT_ID="${RG_ID}/providers/Microsoft.Authorization/policyAssignments/${ASSIGNMENT}"

# Verify the assignment exists before creating an exemption that would silently
# apply to nothing.
az policy assignment show --name "${ASSIGNMENT}" --resource-group "${RG}" --output none 2>/dev/null || {
  echo "No policy assignment named '${ASSIGNMENT}' on ${RG}." >&2
  echo "Assignments in force:" >&2
  az policy assignment list --resource-group "${RG}" --disable-scope-strict-match --query '[].name' -o tsv >&2
  exit 1
}

EXPIRES_ON="$(date -u -d "+${MINUTES} minutes" +%Y-%m-%dT%H:%M:%SZ)"
EXEMPTION_NAME="temp-$(date -u +%Y%m%d%H%M%S)"

cat <<EOF

  GRANTING A TEMPORARY POLICY EXEMPTION

  resource group   ${RG}
  assignment       ${ASSIGNMENT}
  exemption name   ${EXEMPTION_NAME}
  expires          ${EXPIRES_ON}  (${MINUTES} minutes)
  reason           ${REASON}

  This suspends everything '${ASSIGNMENT}' denies on ${RG} for that window,
  not only the resource you are trying to create.

  Resources created during the window keep existing, and keep billing, after
  the exemption expires. Expiry is not a teardown.

EOF

read -r -p "Type the assignment name to confirm (${ASSIGNMENT}): " confirm
if [[ "${confirm}" != "${ASSIGNMENT}" ]]; then
  echo "Names do not match. Aborted. No exemption was created."
  exit 1
fi

az policy exemption create \
  --name "${EXEMPTION_NAME}" \
  --policy-assignment "${ASSIGNMENT_ID}" \
  --scope "${RG_ID}" \
  --exemption-category Waiver \
  --expires-on "${EXPIRES_ON}" \
  --description "${REASON}" \
  --display-name "temporary elevation: ${REASON}" \
  --output none

mkdir -p "$(dirname "${AUDIT_LOG}")"
printf '%s\t%s\t%s\n' \
  "$(date -Is)" \
  "EXEMPTION GRANTED: ${RG}/${ASSIGNMENT} as ${EXEMPTION_NAME} until ${EXPIRES_ON}" \
  "${REASON}" >> "${AUDIT_LOG}"

echo "Granted. Expires ${EXPIRES_ON}."
echo "Revoke early with: ./scripts/revoke-exemption.sh ${RG} ${EXEMPTION_NAME}"
echo
echo "Azure Policy takes up to a few minutes to propagate an exemption."

# Emitted last so a caller can capture it: echo "$(... | tail -1)"
echo "${EXEMPTION_NAME}"
