#!/usr/bin/env bash
#
# Revoke a policy exemption early, closing the gate before its expiry.
#
#   ./scripts/revoke-exemption.sh <resource-group> <exemption-name>
#   ./scripts/revoke-exemption.sh <resource-group> --list
#
# Revoking stops further creations. It does not remove anything created while
# the exemption was open, and it does not stop those resources billing.

set -euo pipefail

RG="${1:?usage: $0 <resource-group> <exemption-name>|--list}"
NAME="${2:?usage: $0 <resource-group> <exemption-name>|--list}"

AUDIT_LOG="${WARDS_AUDIT_LOG:-${HOME}/.wards/audit.log}"
RG_ID="$(az group show --name "${RG}" --query id -o tsv)"

if [[ "${NAME}" == "--list" ]]; then
  echo "Open exemptions on ${RG}:"
  az policy exemption list --scope "${RG_ID}" \
    --query '[].{name:name, assignment:policyAssignmentId, expires:expiresOn, why:description}' \
    -o table
  exit 0
fi

az policy exemption delete --name "${NAME}" --scope "${RG_ID}" --output none

mkdir -p "$(dirname "${AUDIT_LOG}")"
printf '%s\t%s\t%s\n' \
  "$(date -Is)" "EXEMPTION REVOKED: ${RG}/${NAME}" "manual revoke" >> "${AUDIT_LOG}"

echo "Revoked ${NAME} on ${RG}. The gate is closed."
