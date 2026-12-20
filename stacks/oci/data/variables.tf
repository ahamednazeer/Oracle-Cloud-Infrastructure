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
  description = "Additional freeform tags merged onto data stack resources."
  type        = map(string)
  default     = {}
}

variable "data_id" {
  description = "Data compartment OCID from platform stack placement.data_id."
  type        = string
  nullable    = false
}

variable "ad" {
  description = "OCI availability domain for the retained block volume."
  type        = string
  nullable    = false
}

variable "data_gb" {
  description = "Retained block volume size in GB (50-150 GB within Always Free 200 GB cap)."
  type        = number
  nullable    = false
}

variable "backup_days" {
  description = "Daily incremental block backup retention in days (1-3)."
  type        = number
  default     = 3
  nullable    = false
}

variable "existing_volume_id" {
  description = "Optional existing block volume OCID to credit on refresh."
  type        = string
  default     = null
}

variable "backup_instance_id" {
  description = "Optional workload compute instance OCID bound to the single-writer backup dynamic group."
  type        = string
  default     = null
}

variable "logical_backup" {
  description = "Decimal byte budget for encrypted logical database backups in Standard Object Storage."
  type = object({
    daily_bytes          = number
    state_bytes          = number
    other_bytes          = number
    headroom_bytes       = number
    standard_limit_bytes = number
  })
  nullable = false
}
