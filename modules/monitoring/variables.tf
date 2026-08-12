variable "client" {
  description = "Client or organization short name. Used in every resource name and tag."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{1,22}[a-z0-9]$", var.client))
    error_message = "client must be 3-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "workload" {
  description = "What is being monitored, e.g. lab, timelog, platform."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{0,22}[a-z0-9]$", var.workload))
    error_message = "workload must be 2-24 characters, lowercase alphanumeric or hyphen, and may not start or end with a hyphen."
  }
}

variable "resource_group_name" {
  description = "Resource group. Must already exist."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "alert_emails" {
  description = "Addresses that receive alerts. Required with no default: an alert nobody receives is a dashboard, not monitoring."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "alert_emails must contain at least one address. Alerts that go nowhere are not monitoring."
  }
}

variable "daily_quota_gb" {
  description = <<-EOT
    Hard ceiling on Log Analytics ingestion per day, in GB. This is a COST CONTROL.

    Ingestion beyond the monthly free grant (5 GB) costs $2.76/GB. Container
    insights on a busy cluster can produce several GB a day, so an uncapped
    workspace is an open-ended bill -- the single most common way an Azure
    monitoring setup surprises someone.

    The default of 0.2 GB/day keeps a month inside the free grant. When the cap
    is hit, ingestion STOPS until the next day and that data is lost forever:
    predictable cost bought with incomplete data. Raise it deliberately.

    -1 disables the cap entirely. Only do that with a budget alert watching.
  EOT
  type        = number
  default     = 0.2
}

variable "retention_days" {
  description = "Log retention. 31 days is included; beyond that costs $0.12/GB/month."
  type        = number
  default     = 30

  validation {
    condition     = var.retention_days >= 7 && var.retention_days <= 730
    error_message = "retention_days must be between 7 and 730."
  }
}

variable "metric_alerts" {
  description = <<-EOT
    Metric alert rules, keyed by name. Each rule costs about $0.10/month.

    Example:
      {
        cpu = {
          description = "CPU above 80% for 15 minutes"
          metric_namespace = "Microsoft.Compute/virtualMachines"
          metric_name      = "Percentage CPU"
          aggregation      = "Average"
          operator         = "GreaterThan"
          threshold        = 80
          severity         = 2
          window_size      = "PT15M"
          frequency        = "PT5M"
        }
      }
  EOT
  type = map(object({
    description      = string
    metric_namespace = string
    metric_name      = string
    aggregation      = string
    operator         = string
    threshold        = number
    severity         = optional(number, 3)
    window_size      = optional(string, "PT15M")
    frequency        = optional(string, "PT5M")
  }))
  default = {}
}

variable "target_resource_ids" {
  description = "Resource IDs the metric alerts are evaluated against. Every rule applies to all of them, so keep one module instance per resource type."
  type        = list(string)
  default     = []
}

variable "alert_on_resource_group_deletion" {
  description = "Alert when the resource group itself is deleted -- the most destructive administrative action available, and free to watch. Not a catch-all delete alert: the Administrative activity category includes writes too, and a rule noisy enough to be muted is worse than no rule."
  type        = bool
  default     = true
}

variable "managed_by" {
  description = "Value of the managed-by tag."
  type        = string
  default     = "wards-agent"
}

variable "extra_tags" {
  description = "Additional tags merged over the conventional ones."
  type        = map(string)
  default     = {}
}
