# Module: `network`

A virtual network and a single subnet sized for AKS nodes. Deliberately minimal — it exists so the `aks` module has somewhere to put node NICs, not to be a general-purpose networking module.

Resources are named `<type>-<client>-<workload>` and tagged `managed-by`, `client`, `workload`.

## Usage

```hcl
module "network" {
  source = "git::https://github.com/awall451/crucible.git//modules/network?ref=v0.4.0"

  client              = "acme"
  workload            = "platform"
  resource_group_name = "rg-acme-platform"
  location            = "eastus2"
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `client` | string | **required** | Client short name. 3–24 chars, lowercase alphanumeric or hyphen. Used in names and tags. |
| `workload` | string | **required** | What the network is for, e.g. `lab`, `platform`. |
| `resource_group_name` | string | **required** | Must already exist. Creating resource groups is a privileged human operation. |
| `location` | string | **required** | Azure region. |
| `vnet_cidr` | string | `10.42.0.0/16` | Virtual network address space. |
| `node_subnet_cidr` | string | `10.42.0.0/20` | Node NIC subnet. Pods do not consume addresses here under overlay networking. |
| `managed_by` | string | `wards-agent` | Value of the `managed-by` tag. |
| `extra_tags` | map(string) | `{}` | Merged over the conventional tags. |

## Outputs

| Name | Description |
|---|---|
| `vnet_id` | Resource ID of the virtual network. |
| `vnet_name` | Name of the virtual network. |
| `node_subnet_id` | Subnet ID to pass to the `aks` module. |
| `tags` | The tag set applied. Reuse for consistency across a stack. |

## Notes

`client` has no default on purpose. A default would let a misconfigured stack silently tag one organization's resources with another's name, which is worse than a failed plan.
