variable "tenancy_id" {
  description = "OCI tenancy root OCID."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.", var.tenancy_id))
    error_message = "Supply a valid OCI tenancy OCID."
  }
}

variable "name" {
  description = "Resource name prefix (typically project-environment)."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Freeform tags applied to IAM policies and budgets."
  type        = map(string)
  nullable    = false
}

variable "compartments" {
  description = "Compartment OCIDs for project, platform, production, and data ownership boundaries."
  type = object({
    project    = string
    platform   = string
    production = string
    data       = string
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

  validation {
    condition     = length(distinct(values(var.groups))) == length(var.groups) && alltrue([for id in values(var.groups) : can(regex("^ocid1\\.group\\.[A-Za-z0-9.]+$", id))])
    error_message = "Each operational role needs a distinct approved OCI group OCID."
  }
}

variable "bastion_id" {
  description = "OCID of the OCI Bastion scoped to the operator role policy."
  type        = string
  nullable    = false
}

variable "private_cidr" {
  description = "Private subnet CIDR allowed as Bastion port-forwarding target."
  type        = string
  nullable    = false
}

variable "billing_currency" {
  description = "Tenancy rate-card billing currency (USD or INR)."
  type        = string
  nullable    = false

  validation {
    condition     = contains(["USD", "INR"], var.billing_currency)
    error_message = "billing_currency must be USD or INR."
  }
}

variable "budget_amount" {
  description = "Monthly tenancy-wide actual-cost alert threshold (1 USD or 100 INR)."
  type        = number
  nullable    = false

  validation {
    condition     = var.billing_currency == "USD" ? var.budget_amount == 1 : var.budget_amount == 100
    error_message = "Use 1 USD or 100 INR for the Always Free cost alert."
  }
}

variable "alert_email" {
  description = "Email address for tenancy budget alert notifications."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[^@, ]+@[^@, ]+\\.[^@, ]+$", var.alert_email))
    error_message = "Supply a valid email address for budget alerts."
  }
}
