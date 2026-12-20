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
  description = "Additional freeform tags merged onto application resources."
  type        = map(string)
  default     = {}
}

variable "state_bucket" {
  description = "Remote OCI state bucket name used to auto-discover platform and data stack outputs."
  type        = string
  default     = null
}

variable "state_namespace" {
  description = "Remote OCI Object Storage namespace used to auto-discover platform and data stack outputs."
  type        = string
  default     = null
}

variable "host" {
  description = "Always Free A1 Flex compute host specification (ad is auto-discovered when omitted)."
  type = object({
    ad             = optional(string)
    fd             = optional(string, "FAULT-DOMAIN-1")
    image_name     = string
    shape          = optional(string, "VM.Standard.A1.Flex")
    ocpus          = optional(number, 2)
    memory_gb      = optional(number, 12)
    boot_gb        = optional(number, 50)
    ssh_public_key = string
  })
  nullable = false

  validation {
    condition     = can(regex("^Canonical-Ubuntu-24\\.04-aarch64-[0-9.]+-[0-9]+$", var.host.image_name))
    error_message = "Select an exact Ubuntu 24.04 ARM64 platform image."
  }
}

variable "placement" {
  description = "Optional override for platform stack placement outputs (auto-discovered from remote state when null)."
  type = object({
    production_id = string
    data_id       = string
    network = object({
      vcn_id            = string
      public_subnet_id  = string
      private_subnet_id = string
      host_nsg_id       = string
      lb_nsg_id         = string
    })
  })
  default = null

  validation {
    condition     = var.placement == null ? true : (var.placement.production_id != var.placement.data_id && var.placement.network.host_nsg_id != var.placement.network.lb_nsg_id && var.placement.network.public_subnet_id != var.placement.network.private_subnet_id)
    error_message = "Supply independent data and production compartments and separate ingress and host networks."
  }
}

variable "volume_id" {
  description = "Optional override for retained block volume OCID (auto-discovered from data remote state when null)."
  type        = string
  default     = null
}

variable "existing_boot_id" {
  description = "Optional existing boot volume OCID to credit on refresh."
  type        = string
  default     = null
}

variable "backup_recipient" {
  description = "Public age1... encryption recipient for encrypted PostgreSQL logical backups."
  type        = string
  default     = null

  validation {
    condition     = var.backup_recipient == null ? true : can(regex("^age1[a-z0-9]{58}$", var.backup_recipient))
    error_message = "Provide a valid public age1 recipient key."
  }
}

variable "backup" {
  description = "Optional full override for logical backup settings (auto-discovered from data remote state + backup_recipient when null)."
  type = object({
    bucket           = string
    namespace        = string
    recipient        = string
    max_dump_bytes   = number
    max_bucket_bytes = number
  })
  default = null
}

variable "alert_email" {
  description = "Email recipient for compute health alarms and lifecycle event notifications."
  type        = string
  nullable    = false

  validation {
    condition     = can(regex("^[^@, ]+@[^@, ]+\\.[^@, ]+$", var.alert_email))
    error_message = "Supply a valid email address for health notifications."
  }
}
