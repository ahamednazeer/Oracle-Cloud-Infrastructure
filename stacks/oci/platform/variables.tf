variable "tenancy_id" {
  description = "OCI tenancy root OCID."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.", var.tenancy_id))
    error_message = "Supply a valid OCI tenancy OCID."
  }
}

variable "region" {
  description = "OCI home region identifier."
  type        = string
  nullable    = false
}

variable "profile" {
  description = "OCI SecurityToken profile name (DEFAULT for GitHub OIDC sessions)."
  type        = string
  default     = "DEFAULT"
  nullable    = false
}

variable "project" {
  description = "Short lowercase project identifier."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,29}$", var.project))
    error_message = "Use a short lowercase project name."
  }
}

variable "environment" {
  description = "Target environment name (e.g., dev, prod)."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,29}$", var.environment))
    error_message = "Use a short lowercase environment name."
  }
}

variable "tags" {
  description = "Additional freeform tags merged onto platform resources."
  type        = map(string)
  default     = {}
}

variable "network" {
  description = "VCN, subnet, Bastion, and egress configuration."
  type = object({
    dns_label         = optional(string, "appvcn")
    vcn_cidr          = string
    public_cidr       = string
    private_cidr      = string
    admin_cidr        = string
    feed_port         = optional(number)
    allow_http_egress = optional(bool, false)
    bastion_ttl       = optional(number, 3600)
  })
  nullable = false
}

variable "groups" {
  description = "Existing IAM group OCIDs mapped to least-privilege operational roles."
  type = object({
    discovery = string
    planner   = string
    workload  = string
    storage   = string
    backup    = string
    recovery  = string
    operator  = string
  })
  nullable = false
}

variable "billing_currency" {
  description = "Tenancy rate-card billing currency (USD or INR)."
  type        = string
  nullable    = false
}

variable "budget_amount" {
  description = "Monthly tenancy-wide actual-cost alert threshold (1 USD or 100 INR)."
  type        = number
  nullable    = false
}

variable "alert_email" {
  description = "Email address for tenancy budget alert notifications."
  type        = string
  nullable    = false
}
