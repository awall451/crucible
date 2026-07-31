# Example: `minimal`

The smallest crucible configuration that produces a working cluster: a virtual network and an AKS cluster in a resource group that already exists.

Start here for a new engagement. Copy this directory into the client's own repository — client infrastructure should live in the client's tenant and the client's repo, not alongside anyone else's.

## Use

```bash
cp terraform.tfvars.example terraform.tfvars
${EDITOR:-vi} terraform.tfvars

terraform init
terraform plan
terraform apply
```

## Before this will work

Three privileged steps happen first, performed by a human with rights on the subscription:

1. **Resource group** — `terraform` here does not create it.
2. **Resource providers registered** — `Microsoft.ContainerService`, `Microsoft.Compute`, `Microsoft.Network`, `Microsoft.OperationalInsights`. Registration is subscription-scoped. Skipping it surfaces later as a misleading `SubscriptionNotFound`.
3. **State backend** — this example uses local state for readability. Any real engagement needs remote state; see the repository README.

## Cost

The defaults bill roughly **$5.49/day (~$165/month)** in `eastus2`. Estimates, not quotes; breakdown in the [`aks` module README](../../modules/aks/README.md#cost). The cluster bills for every hour it exists.

For production, set `sku_tier = "Standard"` on the `aks` module for the control-plane SLA, and enable autoscaling with an explicit `max_node_count` — that maximum is the ceiling on your hourly compute bill.

## Version pinning

Module sources are pinned to a tag (`?ref=v0.2.0`). Tracking `main` instead would let an upstream change alter a client's infrastructure on the next `terraform init`. Bump the ref deliberately, review the plan, then apply.
