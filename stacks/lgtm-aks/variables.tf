variable "subscription_id" {
  description = "Azure subscription. No default on purpose."
  type        = string
}

variable "client" {
  description = "Client short name, used in resource names and tags."
  type        = string
}

variable "workload" {
  description = "Workload short name. Default lgtm."
  type        = string
  default     = "lgtm"
}

variable "resource_group_name" {
  description = "Pre-existing, warded resource group. Never created by this stack."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
  default     = "eastus2"
}

variable "node_count" {
  type    = number
  default = 2
}

variable "vm_size" {
  description = "Node size. B-series is not offered for AKS on free-credit subscriptions; D2as_v6 is the cheapest that works here."
  type        = string
  default     = "Standard_D2as_v6"
}

variable "teardown_deadline" {
  description = "Date (YYYY-MM-DD) by which this lab must be destroyed. Tag only; not enforced by Terraform."
  type        = string
}

variable "grafana_service_type" {
  description = "ClusterIP (port-forward only) or LoadBalancer (public IP on the AKS Standard LB, ~$0.01/h extra)."
  type        = string
  default     = "ClusterIP"
  validation {
    condition     = contains(["ClusterIP", "LoadBalancer"], var.grafana_service_type)
    error_message = "grafana_service_type must be ClusterIP or LoadBalancer."
  }
}

variable "retention_hours" {
  description = "Loki/Tempo retention and Mimir block retention, in hours. Keep short for a lab."
  type        = number
  default     = 168
}

variable "synthetic_targets" {
  description = "URLs probed by blackbox-exporter (uptime/TLS/latency). The honest way to monitor Static Web Apps on the Free tier."
  type        = list(string)
  default     = ["https://sigilworks.dev/", "https://timelog.sigilworks.dev/"]
}

# --- Grafana Cloud (optional second destination) -----------------------------
# When set, Alloy ships the same telemetry to Grafana Cloud as well ("both").
# Leave null to ship only to the in-cluster LGTM stack.
variable "grafana_cloud" {
  description = "Grafana Cloud stack endpoints + an Access Policy token with metrics:write, logs:write, traces:write. null = disabled."
  type = object({
    prometheus_url  = string # e.g. https://prometheus-prod-XX.grafana.net/api/prom/push
    prometheus_user = string
    loki_url        = string # e.g. https://logs-prod-XXX.grafana.net/loki/api/v1/push
    loki_user       = string
    tempo_url       = string # e.g. https://tempo-prod-XX.grafana.net:443  (OTLP gRPC) or .../otlp (http)
    tempo_user      = string
    token           = string
  })
  default   = null
  sensitive = true
}

variable "managed_by" {
  type    = string
  default = "wards-agent"
}
