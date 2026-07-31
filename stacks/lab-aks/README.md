# Stack: `lab-aks`

**A disposable lab, not a reference architecture.**

This is the stack the repo author actually runs. It is public because there is nothing secret in it and because a worked example beats a hypothetical one — but it is tuned for a short-lived experiment on a credit window, and several of its choices are wrong for anything a client depends on:

| Choice | Why here | Why not in production |
|---|---|---|
| `sku_tier = "Free"` | No control-plane charge | No uptime SLA |
| Autoscaling off, fixed 2 nodes | Predictable hourly rate | No response to load |
| Single node pool | Cheapest that schedules | No system/user workload separation |
| No ingress controller | Avoids a second load balancer (~$18/mo) | Nothing is reachable from outside |
| `teardown_deadline` tag | It is meant to be destroyed | Production has no teardown date |

For a neutral starting point, see [`examples/minimal`](../../examples/minimal).

## Cost

Roughly **$5.24/day** as configured — 2 × `Standard_D2as_v6` (2 vCPU / 8 GiB AMD x64) plus ~$0.88/day of load balancer, public IP, and disks. Estimates, not quotes; `apply.sh` fetches the live rate before asking you to confirm. Cheaper sizes in the [`aks` module README](../../modules/aks/README.md#cost).

Note the SKU: **B-series is not offered for AKS on every subscription**, and where it is unavailable the failure is a create-time 400 rather than a plan error.

It bills for every hour it exists, whether or not you are using it. Destroy it when you stop for the week, not when you are finished with it.

## Use

```bash
cp terraform.tfvars.example terraform.tfvars
${EDITOR:-vi} terraform.tfvars      # subscription_id, client, resource_group_name

../../scripts/apply.sh   stacks/lab-aks
../../scripts/destroy.sh stacks/lab-aks
```

Modules are consumed by local path (`../../modules/aks`) rather than by pinned tag, so a module change is exercised here immediately. That is deliberate: if a change breaks something, the lab should be what finds out, not a client.
