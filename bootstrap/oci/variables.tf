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
  description = "OCI CLI/SDK SecurityToken profile name (DEFAULT for GitHub OIDC sessions)."
  type        = string
  default     = "DEFAULT"
  nullable    = false

  validation {
    condition     = length(trimspace(var.profile)) > 0
    error_message = "Supply a non-empty OCI SecurityToken profile name."
  }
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
  description = "Additional freeform tags merged onto bootstrap resources."
  type        = map(string)
  default     = {}
}

variable "state_compartment_id" {
  description = "Existing administrative compartment OCID hosting the Terraform state bucket."
  type        = string
  nullable    = false

  validation {
    condition     = var.state_compartment_id == var.tenancy_id || startswith(var.state_compartment_id, "ocid1.compartment.")
    error_message = "Select an existing administrative compartment or tenancy OCID."
  }
}

variable "bucket_name" {
  description = "Unique lowercase name for the private versioned Terraform state bucket."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{2,62}$", var.bucket_name))
    error_message = "Choose a unique lowercase bucket name (3-63 chars)."
  }
}

variable "namespace" {
  description = "Optional OCI Object Storage namespace (auto-discovered via data source when null)."
  type        = string
  default     = null
}

variable "state_groups" {
  description = "Planner and writer IAM group OCIDs per remote stack (platform, data, application)."
  type        = map(object({ planner = string, writer = string }))

  validation {
    condition     = toset(keys(var.state_groups)) == toset(["platform", "data", "application"]) && alltrue([for id in flatten([for g in values(var.state_groups) : values(g)]) : can(regex("^ocid1\\.group\\.[A-Za-z0-9.]+$", id))])
    error_message = "Supply valid OCI group OCIDs for platform, data, and application planner/writer roles."
  }
}
