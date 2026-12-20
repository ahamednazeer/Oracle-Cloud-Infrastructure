variable "tenancy_id" {
  description = "OCI tenancy root OCID."
  type        = string
  nullable    = false
}

variable "compartment_id" {
  description = "OCI data compartment OCID for retained block storage and logical backups."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^ocid1\\.compartment\\.[a-z0-9.-]+$", var.compartment_id))
    error_message = "Use a dedicated data compartment OCID."
  }
}

variable "region" {
  description = "OCI home region identifier."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.region))
    error_message = "Provide a valid OCI region identifier."
  }
}

variable "name" {
  description = "Resource name prefix (typically project-environment)."
  type        = string
  nullable    = false
}

variable "project" {
  description = "Short lowercase project identifier for ownership tag validation."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Freeform tags applied to storage and backup resources."
  type        = map(string)
  nullable    = false
}

variable "ad" {
  description = "OCI availability domain where the retained block volume is placed."
  type        = string
  nullable    = false
}

variable "data_gb" {
  description = "Size in GB of the retained block volume (50 to 150 GB within the 200 GB Always Free cap)."
  type        = number
  nullable    = false

  validation {
    condition     = var.data_gb >= 50 && var.data_gb <= 150 && var.data_gb == floor(var.data_gb)
    error_message = "Reserve at least 50 GB for boot and use whole GB between 50 and 150."
  }
}

variable "backup_days" {
  description = "Retention in days (1-3) for daily incremental block volume backups."
  type        = number
  default     = 3
  nullable    = false

  validation {
    condition     = contains([1, 2, 3], var.backup_days)
    error_message = "Select 1 to 3 days within the shared Always Free five-backup allowance."
  }
}

variable "existing_volume_id" {
  description = "Optional existing block volume OCID to credit on refresh when checking free quota."
  type        = string
  default     = null
}

variable "backup_instance_id" {
  description = "Optional compute instance OCID bound to the single-writer backup dynamic group."
  type        = string
  default     = null

  validation {
    condition     = var.backup_instance_id == null || can(regex("^ocid1\\.instance\\.[a-z0-9-]+\\.[a-z0-9-]+\\.[a-zA-Z0-9]+$", var.backup_instance_id))
    error_message = "Provide a valid OCI compute instance OCID or null."
  }
}

variable "logical_backup" {
  description = "Decimal byte budget for encrypted logical PostgreSQL dumps in Standard Object Storage."
  type = object({
    daily_bytes          = number
    state_bytes          = number
    other_bytes          = number
    headroom_bytes       = number
    standard_limit_bytes = number
  })
  nullable = false

  validation {
    condition = try(
      alltrue([for n in values(var.logical_backup) : n == floor(n) && n >= 0]) &&
      var.logical_backup.daily_bytes > 0 &&
      var.logical_backup.state_bytes > 0 &&
      var.logical_backup.headroom_bytes > 0 &&
      var.logical_backup.standard_limit_bytes <= 10000000000 &&
      4 * var.logical_backup.daily_bytes + var.logical_backup.state_bytes + var.logical_backup.other_bytes + var.logical_backup.headroom_bytes <= var.logical_backup.standard_limit_bytes,
      false
    )
    error_message = "Reserve four daily dumps plus state versions, other usage, and headroom within the 10 GB Always Free Standard Object Storage cap."
  }
}
