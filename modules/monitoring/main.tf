locals {
  name = "${var.client}-${var.workload}"

  tags = merge(
    {
      "managed-by" = var.managed_by
      "client"     = var.client
      "workload"   = var.workload
    },
    var.extra_tags,
  )

  # Metric alerts need something to evaluate against. Creating them with an
  # empty scope produces rules that silently never fire.
  metric_alerts = length(var.target_resource_ids) > 0 ? var.metric_alerts : {}
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${local.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = var.retention_days

  # The cost ceiling. See the daily_quota_gb variable for what it trades away.
  daily_quota_gb = var.daily_quota_gb

  tags = local.tags
}

resource "azurerm_monitor_action_group" "this" {
  name                = "ag-${local.name}"
  resource_group_name = var.resource_group_name
  short_name          = substr(replace(var.workload, "-", ""), 0, 12)
  tags                = local.tags

  dynamic "email_receiver" {
    for_each = toset(var.alert_emails)
    content {
      name                    = "email-${index(var.alert_emails, email_receiver.value)}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

resource "azurerm_monitor_metric_alert" "this" {
  for_each = local.metric_alerts

  name                = "alert-${local.name}-${each.key}"
  resource_group_name = var.resource_group_name
  scopes              = var.target_resource_ids
  description         = each.value.description
  severity            = each.value.severity
  window_size         = each.value.window_size
  frequency           = each.value.frequency
  tags                = local.tags

  criteria {
    metric_namespace = each.value.metric_namespace
    metric_name      = each.value.metric_name
    aggregation      = each.value.aggregation
    operator         = each.value.operator
    threshold        = each.value.threshold
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

# Watches for deletion of the resource group itself -- the single most
# destructive administrative action available, and free to alert on.
#
# Deliberately NOT an alert on every resource deletion: the Administrative
# category covers writes as well as deletes, so a catch-all rule is noisy
# enough that people mute it, which is worse than not having it.
resource "azurerm_monitor_activity_log_alert" "deletion" {
  count = var.alert_on_resource_group_deletion ? 1 : 0

  name                = "alert-${local.name}-rg-deleted"
  resource_group_name = var.resource_group_name
  location            = "global"
  scopes              = [data.azurerm_resource_group.this.id]
  description         = "Resource group ${var.resource_group_name} was deleted."
  tags                = local.tags

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Resources/subscriptions/resourceGroups/delete"
    level          = "Critical"
  }

  action {
    action_group_id = azurerm_monitor_action_group.this.id
  }
}

data "azurerm_resource_group" "this" {
  name = var.resource_group_name
}
