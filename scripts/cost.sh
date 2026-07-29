#!/usr/bin/env bash
#
# Month-to-date spend for the lab resource group, and what is currently running.
# Read-only.
#
# Cost Management data lags actual usage by up to 24 hours, and a scoped agent
# identity may lack the permission to read it at all. When the query fails, the
# resource inventory below still tells you what exists and is billing.

set -euo pipefail

RG="${1:-rg-sigilworks-lab}"

echo "==> resources currently deployed in ${RG}"
az resource list --resource-group "${RG}" \
  --query '[].{name:name, type:type, location:location}' -o table 2>/dev/null \
  || echo "(cannot list resources in ${RG})"

echo
echo "==> AKS-managed node group"
NODE_RG="$(az aks list --resource-group "${RG}" --query '[0].nodeResourceGroup' -o tsv 2>/dev/null || echo '')"
if [[ -n "${NODE_RG}" ]]; then
  az resource list --resource-group "${NODE_RG}" \
    --query '[].{name:name, type:type}' -o table 2>/dev/null \
    || echo "(cannot list resources in ${NODE_RG})"
else
  echo "(no AKS cluster found)"
fi

echo
echo "==> month-to-date cost"
START="$(date -u +%Y-%m-01)"
END="$(date -u +%Y-%m-%d)"
SUB="$(az account show --query id -o tsv)"

az costmanagement query \
  --type ActualCost \
  --timeframe Custom \
  --time-period from="${START}" to="${END}" \
  --scope "/subscriptions/${SUB}/resourceGroups/${RG}" \
  --dataset-aggregation '{"total":{"name":"Cost","function":"Sum"}}' \
  --dataset-grouping name=ServiceName type=Dimension \
  -o table 2>/dev/null \
  || cat <<EOF
(Cost Management query failed. Usually this means the signed-in identity lacks
Cost Management Reader, or usage has not been aggregated yet. Check the portal:
Cost Management > Cost analysis, scoped to ${RG}.)
EOF

echo
echo "Remember: the free credit expires and does not roll over. Anything still"
echo "running after it expires bills at pay-as-you-go rates."
