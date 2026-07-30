# Module: `aks`

An AKS cluster with overlay networking, a system node pool, and workload identity enabled. Defaults are chosen to be cheap and predictable rather than production-grade — see [Cost](#cost).

Resources are named `<type>-<client>-<workload>` and tagged `managed-by`, `client`, `workload`.

## Usage

```hcl
module "network" {
  source = "git::https://github.com/awall451/crucible.git//modules/network?ref=v0.1.0"

  client              = "acme"
  workload            = "platform"
  resource_group_name = "rg-acme-platform"
  location            = "eastus2"
}

module "aks" {
  source = "git::https://github.com/awall451/crucible.git//modules/aks?ref=v0.1.0"

  client              = "acme"
  workload            = "platform"
  resource_group_name = "rg-acme-platform"
  location            = "eastus2"
  node_subnet_id      = module.network.node_subnet_id
}
```

## Cost

The defaults bill roughly **$2.88/day (~$86/month)** in `eastus2` at pay-as-you-go rates — estimates, not quotes:

| Component | Rate | Per day |
|---|---|---|
| 2 × Standard_B2s nodes | ~$0.083/hr | ~$2.00 |
| Standard load balancer | ~$0.025/hr | ~$0.60 |
| Standard public IP | ~$0.005/hr | ~$0.12 |
| 2 × 32 GiB managed disk | — | ~$0.16 |
| Control plane (`sku_tier = "Free"`) | $0.00 | $0.00 |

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
| `vm_size` | string | `Standard_B2s` | Must satisfy any allowed-SKUs policy on the resource group. |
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

## Notes

`kube_config_raw` is marked sensitive but still lands in state. Treat the state file as a credential store and keep its storage account private; prefer `az aks get-credentials` over writing this output to disk.

`ignore_changes` covers `kubernetes_version` and `node_count`, because AKS patches versions and the autoscaler moves node counts. Without it, every plan after a platform patch shows a diff you did not cause.
