terraform {
  required_version = ">= 1.6.0"
}

variable "env_id" { type = string }
variable "owner" { type = string }
variable "cost_center" { type = string }
variable "ttl_hours" { type = number default = 24 }
variable "expires_at" { type = string }

locals {
  common_tags = {
    ManagedBy  = "self-service-idp"
    EnvType    = "ephemeral"
    EnvId      = var.env_id
    Owner      = var.owner
    CostCenter = var.cost_center
    TtlHours   = tostring(var.ttl_hours)
    ExpiresAt  = var.expires_at
  }
}

# Example: Kubernetes Namespace with TTL annotations
resource "kubernetes_namespace_v1" "ephemeral" {
  metadata {
    name = "ephemeral-${var.env_id}"
    labels = {
      "env-type"   = "ephemeral"
      "env-id"     = var.env_id
      "expires-at" = replace(var.expires_at, ":", "-")
    }
    annotations = {
      "owner"      = var.owner
      "expires-at" = var.expires_at
      "ttl-hours"  = tostring(var.ttl_hours)
    }
  }
}
