# Module: `monitoring`

A Log Analytics workspace with a hard ingestion cap, an action group that emails real people, metric alert rules, and an activity-log alert on resource group deletion.

This is the shape of a managed-service monitoring baseline: cheap, capped, and delivering to someone's inbox rather than a dashboard nobody opens.

## Usage

```hcl
module "monitoring" {
  source = "git::https://github.com/awall451/crucible.git//modules/monitoring?ref=v0.4.0"

  client              = "acme"
  workload            = "timelog"
  resource_group_name = "rg-acme-timelog"
  location            = "eastus2"

  alert_emails   = ["ops@example.com"]
  daily_quota_gb = 0.2

  target_resource_ids = [module.vm.vm_id]
  metric_alerts = {
    cpu = {
      description      = "CPU above 80% for 15 minutes"
      metric_namespace = "Microsoft.Compute/virtualMachines"
      metric_name      = "Percentage CPU"
      aggregation      = "Average"
      operator         = "GreaterThan"
      threshold        = 80
      severity         = 2
    }
  }
}
```

## Cost, and the one way this bites

| Component | Rate |
|---|---|
| Log Analytics ingestion | **5 GB/month free**, then **$2.76/GB** |
| Log retention | 31 days included, then $0.12/GB/month |
| Metric alert rule | ~$0.10/rule/month |
| Action group, activity-log alert | $0.00 |

Ten alert rules and a capped workspace runs about **$1/month**.

**The failure mode is ingestion, not alerts.** Container insights on a working cluster can produce several GB per day. At $2.76/GB, an uncapped workspace quietly turns into $8–40/day — and unlike a VM, nothing about it looks expensive while it happens.

`daily_quota_gb` defaults to `0.2`, which keeps a full month inside the free grant. When the cap is reached, **ingestion stops until the next day and that data is gone**. That is a deliberate trade: predictable cost, incomplete data. Raise it when you know what you are collecting; set `-1` for no cap only with a budget alert watching.

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `client` | string | **required** | Short name for names and tags. |
| `workload` | string | **required** | What is being monitored. |
| `resource_group_name` | string | **required** | Must already exist. |
| `location` | string | **required** | Azure region. |
| `alert_emails` | list(string) | **required** | At least one. No default — see below. |
| `daily_quota_gb` | number | `0.2` | Ingestion ceiling. `-1` disables. |
| `retention_days` | number | `30` | 31 included, then billed. |
| `metric_alerts` | map(object) | `{}` | Rules keyed by name. |
| `target_resource_ids` | list(string) | `[]` | What the rules evaluate. Empty means no rules are created. |
| `alert_on_resource_group_deletion` | bool | `true` | Free. |
| `managed_by` | string | `wards-agent` | Tag value. |
| `extra_tags` | map(string) | `{}` | Merged over conventional tags. |

## Outputs

| Name | Description |
|---|---|
| `workspace_id` | For AKS container insights or VM diagnostic settings. |
| `workspace_name`, `workspace_customer_id` | Name and agent-facing GUID. |
| `action_group_id` | Attach further alerts to it. |
| `alert_names` | Rules created. |
| `daily_quota_gb` | The cap in force. |

## Notes

**`alert_emails` is required with no default.** An alert rule that fires into nothing is a dashboard, not monitoring, and the difference only becomes apparent during an incident.

**Metric alerts need a scope.** With `target_resource_ids` empty, no rules are created at all rather than rules that silently never evaluate.

**Alerting on resource group deletion is free** and is the cheapest possible early warning that something happened outside your process — a stray script, someone in the portal, or an agent doing something it should not have been able to.
