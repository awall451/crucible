# Module: `aks`

An AKS cluster with overlay networking, a system node pool, and workload identity enabled. Defaults are chosen to be cheap and predictable rather than production-grade — see [Cost](#cost).

Resources are named `<type>-<client>-<workload>` and tagged `managed-by`, `client`, `workload`.

## Usage

```hcl
module "network" {
  source = "git::https://github.com/awall451/crucible.git//modules/network?ref=v0.2.0"

  client              = "acme"
  workload            = "platform"
  resource_group_name = "rg-acme-platform"
  location            = "eastus2"
}

module "aks" {
  source = "git::https://github.com/awall451/crucible.git//modules/aks?ref=v0.2.0"

  client              = "acme"
  workload            = "platform"
  resource_group_name = "rg-acme-platform"
  location            = "eastus2"
  node_subnet_id      = module.network.node_subnet_id
}
```

## Cost

The defaults bill roughly **$5.49/day (~$165/month)** in `eastus2` at pay-as-you-go rates — estimates, not quotes:

| Component | Rate | Per day |
|---|---|---|
| 2 × Standard_D2s_v3 nodes | ~$0.192/hr | ~$4.61 |
| Standard load balancer | ~$0.025/hr | ~$0.60 |
| Standard public IP | ~$0.005/hr | ~$0.12 |
| 2 × 32 GiB managed disk | — | ~$0.16 |
| Control plane (`sku_tier = "Free"`) | $0.00 | $0.00 |

Compute dominates, so `vm_size` and `node_count` are the only two knobs that matter much. The fixed overhead is ~$0.88/day whatever you run.

Three defaults exist to hold that number down, and all three are wrong for production:

- **`sku_tier = "Free"`** — no uptime SLA on the control plane. Set `Standard` for anything a client depends on.
- **`auto_scaling_enabled = false`** — a fixed node count is a fixed hourly rate, which is what you want when the risk is an unattended bill rather than a traffic spike.
- **Single node pool** — no separation between system and user workloads.

A cluster bills for every hour it exists, whether or not anything is running on it.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `client` | string | **required** | Client short name, used in names and tags. |
| `workload` | string | **required** | What the cluster is for. |
| `resource_group_name` | string | **required** | Must already exist. |
| `location` | string | **required** | Azure region. |
| `node_subnet_id` | string | **required** | From the `network` module. |
| `kubernetes_version` | string | `null` | `null` takes the AKS default. |
| `sku_tier` | string | `Free` | `Free`, `Standard`, or `Premium`. |
| `node_count` | number | `2` | Used when autoscaling is off. |
| `auto_scaling_enabled` | bool | `false` | Enable the cluster autoscaler. |
| `min_node_count` | number | `null` | Required when autoscaling is on. |
| `max_node_count` | number | `null` | Ceiling on hourly compute cost when autoscaling is on. |
| `vm_size` | string | `Standard_D2s_v3` | Widest availability rather than cheapest. Not constrained by resource-group SKU policy — see below. |
| `os_disk_size_gb` | number | `32` | 30 is the AKS minimum. |
| `network_policy` | string | `calico` | `calico` or `azure`. |
| `pod_cidr` | string | `10.244.0.0/16` | Overlay only; may overlap other networks. |
| `service_cidr` | string | `10.0.0.0/16` | Must not overlap the VNet. |
| `dns_service_ip` | string | `10.0.0.10` | Must sit inside `service_cidr`. |
| `managed_by` | string | `wards-agent` | Value of the `managed-by` tag. |
| `extra_tags` | map(string) | `{}` | Merged over the conventional tags. |

## Outputs

| Name | Description |
|---|---|
| `cluster_name` | For `az aks get-credentials`. |
| `cluster_id` | Resource ID. |
| `node_resource_group` | AKS-managed group holding nodes, disks, and the load balancer. |
| `oidc_issuer_url` | For workload identity federation. |
| `kubelet_identity_object_id` | For granting registry pull access. |
| `tags` | The tag set applied. |
| `kube_config_raw` | Admin kubeconfig. **Sensitive** — full cluster-admin. |

## Node SKU availability

`vm_size` defaults to `Standard_D2s_v3` — chosen for the widest regional availability, not the lowest price. The obvious cheaper pick, `Standard_B2s`, is **frequently not offered for AKS at all**, particularly on free-tier and Microsoft-account subscriptions, and the failure arrives as a create-time 400 rather than a plan error, after policy has already passed:

```
The VM size of Standard_B2s is not allowed in your subscription
in location 'eastus2'. The available VM sizes are '...'
```

Check before applying:

```bash
az vm list-skus --location <region> --resource-type virtualMachines \
  --query "[?starts_with(name,'Standard_D2')].name" -o tsv
```

Small AKS-capable sizes, `eastus2` retail rates:

| SKU | vCPU | RAM | Arch | $/hr |
|---|---|---|---|---|
| `Standard_D2pls_v6` | 2 | 4 GiB | ARM64 | 0.0620 |
| `Standard_D2als_v6` | 2 | 4 GiB | AMD x64 | 0.0804 |
| `Standard_D2ls_v6` | 2 | 4 GiB | Intel x64 | 0.0893 |
| `Standard_D2as_v6` | 2 | 8 GiB | AMD x64 | 0.0908 |
| `Standard_D2s_v3` | 2 | 8 GiB | Intel x64 | 0.0960 |
| `Standard_E2s_v3` | 2 | 16 GiB | Intel x64 | 0.1330 |
| `Standard_D4als_v6` | 4 | 8 GiB | AMD x64 | 0.1610 |

ARM64 is roughly 30% cheaper and every mainstream infra chart now ships multi-arch. It costs you when a vendor image is amd64-only — the failure is a runtime `exec format error`, not a scheduling error — and when building images, since cross-building needs `docker buildx` under emulation. Good for workloads you control end to end; friction on a cluster meant for experimenting with arbitrary software.

A 4 GiB node leaves roughly 2.4–2.7 GiB allocatable after kubelet and system reservations. Enough for ArgoCD and a demo app, not enough to add Prometheus and Grafana later.

Prices move. Check current rates with no credentials required:

```bash
curl -s "https://prices.azure.com/api/retail/prices?\$filter=serviceName%20eq%20'Virtual%20Machines'%20and%20armRegionName%20eq%20'eastus2'%20and%20armSkuName%20eq%20'Standard_D2as_v6'%20and%20priceType%20eq%20'Consumption'" \
  | jq -r '[.Items[] | select(.meterName | test("Spot|Low Priority")|not) | .retailPrice] | min'
```

## Node SKUs are outside resource-group policy

An allowed-VM-SKU policy assigned to the cluster's resource group **does not constrain node size.** The built-in policy evaluates `Microsoft.Compute/virtualMachines` and `virtualMachineScaleSets`, not `managedClusters`, and AKS creates the node scale set in its own managed node resource group — a different group, outside a resource-group-scoped assignment.

Constraining node SKUs requires assigning the policy at subscription or management-group scope. Until then, `vm_size` is governed by review, not enforcement.

## Notes

`kube_config_raw` is marked sensitive but still lands in state. Treat the state file as a credential store and keep its storage account private; prefer `az aks get-credentials` over writing this output to disk.

`ignore_changes` covers `kubernetes_version` and `node_count`, because AKS patches versions and the autoscaler moves node counts. Without it, every plan after a platform patch shows a diff you did not cause.
