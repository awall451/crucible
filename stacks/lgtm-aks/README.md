# Stack: `lgtm-aks`

A complete, small **LGTM** observability stack — **L**oki (logs), **G**rafana, **T**empo (traces), **M**imir (metrics) — on an ephemeral AKS cluster, with **Alloy** collectors (`grafana/k8s-monitoring`) and **blackbox** synthetic probes. Built to be rehearsed on AKS and re-homed: the Helm values in `values/` are the portable part and run unchanged on any cluster (eregion k3s via ArgoCD, Grafana Cloud as a second destination).

Cost shape (eastus2, estimate): 2 × `Standard_D2as_v6` ≈ $4.40/day + Standard LB/IP ≈ $0.70 + disks/blob ≈ $0.30 → **~$5.5/day**. Destroy by `teardown_deadline`.

## What it builds

| Layer | Resource | Notes |
|---|---|---|
| Cluster | `modules/network` + `modules/aks` | Free control plane, fixed 2-node pool, Calico, workload identity on |
| Object store | `azurerm_storage_account` + 6 containers | Loki chunks/ruler, Tempo, Mimir blocks/ruler/alertmanager. Key auth (lab). |
| Loki | `grafana/loki`, `SingleBinary` | caches off, 7-day retention, gateway on :80 |
| Tempo | `grafana/tempo` single binary | OTLP 4317/4318, metrics-generator → Mimir |
| Mimir | `charts/mimir-mono` (local) | `-target=all`, memberlist single member, blob backend. Upstream chart has no monolithic mode. |
| Grafana | `grafana/grafana` | datasources Mimir/Loki/Tempo/**Azure Monitor (MSI)**, 6 community dashboards, 3 alert rules, webhook contact point reserved for the RCA agent |
| Collectors | `grafana/k8s-monitoring` | cluster metrics (kube-state, node-exporter, cAdvisor), events, pod logs, OTLP receivers, annotation autodiscovery; destinations `mimir`/`loki`/`tempo` + optional Grafana Cloud |
| Synthetics | `prometheus-blackbox-exporter` + Alloy `extraConfig` | `probe_success`, TLS expiry, latency for `synthetic_targets` (the only honest telemetry for SWA Free) |

## Run

```bash
# human, once: RG + agent scope + tfstate access + policies (see wards)
cp stacks/lgtm-aks/terraform.tfvars.example stacks/lgtm-aks/terraform.tfvars && $EDITOR stacks/lgtm-aks/terraform.tfvars
./scripts/apply.sh stacks/lgtm-aks

# reach Grafana (ClusterIP default)
az aks get-credentials -g rg-<client>-lgtm -n aks-<client>-lgtm
kubectl -n lgtm port-forward svc/grafana 3000:80   # admin / terraform output -raw grafana_admin_password

# Azure Monitor datasource needs a role the agent may not grant (RBAC is warded):
terraform output -raw azure_monitor_datasource_grant   # human runs it

./scripts/destroy.sh stacks/lgtm-aks
```

## Grafana Cloud as second destination

Set `grafana_cloud = { ... }` in `terraform.tfvars` (stack URLs + user ids from Grafana Cloud → Connections → hosted endpoints; token from Access Policies with `metrics:write logs:write traces:write`). Alloy then fans out every signal to both the in-cluster stack and Grafana Cloud. Same switch carries to eregion.

## Portability to eregion (k3s)

1. Replace the Azure Blob backends in `values/{loki,tempo,mimir}.yaml.tftpl` with MinIO/filesystem (Loki `filesystem`, Tempo `local`, Mimir `filesystem`) or keep Blob and inject the key as a Secret.
2. Ship `values/*.yaml` as plain files (render once with `terraform console` or `envsubst`) into `eregion-manifests` as ArgoCD `Application`s in this order: mimir → loki → tempo → grafana → blackbox → k8s-monitoring.
3. Azure sources still reach eregion outbound-only (Alloy on Azure VMs/AKS → Tailscale/Cloudflare Tunnel → Loki/Mimir/Tempo ingress at home).

## Why these shapes

- Single-binary everything: the stack must fit two small nodes; scale-out topologies are a values change, not a redesign.
- Key-auth object storage: acceptable for a lab, not for a client. Workload identity is the upgrade.
- Grafana provisioning over click-ops: datasources, dashboards, alert rules and contact points are files, so the same Grafana comes up identically on AKS, k3s, or Grafana Cloud (via Terraform `grafana` provider later).
- Synthetic probes for the static sites: Static Web Apps Free has no App Insights; uptime + TLS + latency from the outside is the truthful signal.
