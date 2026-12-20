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

variable "host" {
  description = "Always Free A1 Flex compute host specification and Ubuntu 24.04 ARM64 image name."
  type = object({
    ad             = string
    fd             = string
    image_name     = string
    shape          = string
    ocpus          = number
    memory_gb      = number
    boot_gb        = number
    ssh_public_key = string
  })
  nullable = false

  validation {
    condition     = can(regex("^Canonical-Ubuntu-24\\.04-aarch64-[0-9.]+-[0-9]+$", var.host.image_name))
    error_message = "Select an exact Ubuntu 24.04 ARM64 platform image."
  }
}

variable "placement" {
  description = "Platform stack placement outputs (compartments and network IDs)."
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
  nullable = false

  validation {
    condition     = var.placement.production_id != var.placement.data_id && var.placement.network.host_nsg_id != var.placement.network.lb_nsg_id && var.placement.network.public_subnet_id != var.placement.network.private_subnet_id
    error_message = "Supply independent data and production compartments and separate ingress and host networks."
  }
}

variable "volume_id" {
  description = "Retained block volume OCID from the data stack."
  type        = string
  nullable    = false
}

variable "existing_boot_id" {
  description = "Optional existing boot volume OCID to credit on refresh."
  type        = string
  default     = null
}

variable "backup" {
  description = "Data stack logical backup outputs plus public age encryption recipient."
  type = object({
    bucket           = string
    namespace        = string
    recipient        = string
    max_dump_bytes   = number
    max_bucket_bytes = number
  })
  nullable = false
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
