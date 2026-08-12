# Module: `vm`

A Linux virtual machine with a network interface, a network security group, an optional public IP, and cloud-init support. Password authentication is disabled; an SSH key is the only credential.

Resources are named `<type>-<client>-<workload>` and tagged `managed-by`, `client`, `workload`.

## Usage

```hcl
module "network" {
  source = "git::https://github.com/awall451/crucible.git//modules/network?ref=v0.4.0"

  client              = "acme"
  workload            = "timelog"
  resource_group_name = "rg-acme-timelog"
  location            = "eastus2"
}

module "vm" {
  source = "git::https://github.com/awall451/crucible.git//modules/vm?ref=v0.4.0"

  client              = "acme"
  workload            = "timelog"
  resource_group_name = "rg-acme-timelog"
  location            = "eastus2"
  subnet_id           = module.network.node_subnet_id

  ssh_public_key    = file("~/.ssh/id_ed25519.pub")
  allowed_ssh_cidrs = ["203.0.113.4/32"]        # your address, never 0.0.0.0/0
  cloud_init        = file("${path.root}/../../cloud-init/docker-host.yaml")
}
```

## Cost

`eastus2` retail rates — estimates, not quotes:

| Component | Rate | Per month |
|---|---|---|
| `Standard_B1s` (1 vCPU, 1 GiB) | $0.0104/hr | ~$7.49 |
| Standard static public IP | $0.0050/hr | ~$3.65 |
| 30 GiB StandardSSD (E4) | — | ~$2.40 |
| **Total** | | **~$13.54** |

### Free tier

An Azure free account covers, for 12 months: **750 hours/month of `Standard_B1s`** — enough for one machine running continuously — and **two 64 GiB P6 managed disks**. To land inside both:

```hcl
vm_size         = "Standard_B1s"
os_disk_type    = "Premium_LRS"   # P6 at 64 GiB
os_disk_size_gb = 64
```

**The public IP is not covered.** A Standard static IP bills ~$3.65/month whatever else is free. Set `assign_public_ip = false` if the machine is reachable another way — that is the difference between a genuinely $0 machine and a $44/year one.

Bigger sizes are priced in the [`aks` module README](../aks/README.md#node-sku-availability); the same rates apply. Note that B-series **is** available for standalone VMs even where it is unavailable for AKS node pools — the restriction that bites AKS does not apply here.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `client` | string | **required** | Short name, used in names and tags. |
| `workload` | string | **required** | What the machine is for. |
| `resource_group_name` | string | **required** | Must already exist. |
| `location` | string | **required** | Azure region. |
| `subnet_id` | string | **required** | From the `network` module. |
| `ssh_public_key` | string | **required** | Key *material*, not a path. Use `file(...)`. |
| `allowed_ssh_cidrs` | list(string) | **required** | Sources allowed to reach SSH. `0.0.0.0/0` is rejected. |
| `vm_size` | string | `Standard_B1s` | Free-tier eligible. Subject to allowed-SKU policy. |
| `admin_username` | string | `azureuser` | `admin`/`root` are rejected by Azure. |
| `assign_public_ip` | bool | `true` | ~$3.65/month when true. |
| `cloud_init` | string | `null` | Content, not a path. **Changing it replaces the VM.** |
| `os_disk_size_gb` | number | `30` | 64 + `Premium_LRS` = free-tier P6. |
| `os_disk_type` | string | `StandardSSD_LRS` | `Standard_LRS`, `StandardSSD_LRS`, `Premium_LRS`. |
| `source_image` | object | Ubuntu 24.04 LTS | Must support cloud-init if you use it. |
| `managed_by` | string | `wards-agent` | Value of the `managed-by` tag. |
| `extra_tags` | map(string) | `{}` | Merged over the conventional tags. |

## Outputs

| Name | Description |
|---|---|
| `vm_id`, `vm_name` | Resource ID and name. |
| `private_ip` | Address on the subnet. |
| `public_ip` | Public address, `null` when not assigned. |
| `ssh_command` | Ready-to-paste SSH command. |
| `nsg_name` | The NSG governing inbound access. |
| `principal_id` | System-assigned identity, for granting Azure access. |
| `tags` | The tag set applied. |

## Three things that will bite you

**Editing `cloud_init` destroys and rebuilds the machine.** Azure cannot update `custom_data` in place. The plan says `must be replaced` — read it before approving, because anything living only on that disk is gone. Cloud-init also runs *once*, on first boot; it is provisioning, not configuration management.

**`allowed_ssh_cidrs` is required with no default, and `0.0.0.0/0` is rejected.** Not paranoia: an internet-exposed SSH port receives automated credential-stuffing within hours. Password auth is disabled here, which blunts that, but a required explicit CIDR is the difference between a deliberate exposure and an accidental one. Your address changes — `curl -s ifconfig.me` and update it rather than widening the range.

**A standalone VM *is* covered by resource-group SKU policy.** Unlike AKS node pools, whose scale sets live in a separate managed resource group, this VM sits in the group you name. An allowed-VM-SKU policy will genuinely deny a size outside its list, and the pre-flight in `apply.sh` will predict it.
