variable "compartment_id" {
  description = "OCI compartment OCID where the compute instance is provisioned."
  type        = string
  nullable    = false
}

variable "name" {
  description = "Resource name prefix (typically project-environment)."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Freeform tags applied to the compute instance."
  type        = map(string)
  nullable    = false
}

variable "host" {
  description = "Always Free A1 Flex compute host sizing, placement, and SSH public key."
  type = object({
    ad             = string
    fd             = optional(string)
    shape          = string
    ocpus          = number
    memory_gb      = number
    boot_gb        = number
    ssh_public_key = string
  })
  nullable = false

  validation {
    condition     = var.host.shape == "VM.Standard.A1.Flex" && contains([1, 2, 3, 4], var.host.ocpus) && var.host.memory_gb >= var.host.ocpus && var.host.memory_gb <= 24 && floor(var.host.memory_gb) == var.host.memory_gb
    error_message = "Only Always Free VM.Standard.A1.Flex sizing (1-4 OCPUs, up to 24 GB RAM) is permitted."
  }

  validation {
    condition     = var.host.boot_gb >= 50 && var.host.boot_gb <= 150 && floor(var.host.boot_gb) == var.host.boot_gb
    error_message = "Boot volume must be whole GB between 50 and 150 within the 200 GB Always Free ceiling."
  }

  validation {
    condition     = can(regex("^ssh-(ed25519|rsa) [A-Za-z0-9+/=]+( [^\\r\\n]+)?$", var.host.ssh_public_key))
    error_message = "Supply a valid single OpenSSH ed25519 or rsa public key."
  }
}

variable "image_id" {
  description = "Approved OCI platform image OCID (Ubuntu 24.04 ARM64)."
  type        = string
  nullable    = false
}

variable "subnet_id" {
  description = "Private subnet OCID for the compute VNIC."
  type        = string
  nullable    = false
}

variable "nsg_id" {
  description = "Workload network security group OCID."
  type        = string
  nullable    = false
}

variable "volume_id" {
  description = "Retained block volume OCID to attach to the instance."
  type        = string
  nullable    = false
}

variable "backup" {
  description = "Encrypted logical PostgreSQL backup target settings (public age recipient only)."
  type = object({
    bucket           = string
    namespace        = string
    region           = string
    recipient        = string
    max_dump_bytes   = number
    max_bucket_bytes = number
  })
  nullable = false

  validation {
    condition     = alltrue([for value in [var.backup.bucket, var.backup.namespace, var.backup.region] : can(regex("^[a-zA-Z0-9_-]+$", value))]) && can(regex("^age1[a-z0-9]{58}$", var.backup.recipient)) && var.backup.max_dump_bytes > 0 && var.backup.max_dump_bytes == floor(var.backup.max_dump_bytes) && var.backup.max_bucket_bytes == 4 * var.backup.max_dump_bytes && var.backup.max_bucket_bytes < 10000000000
    error_message = "Require bounded data-stack outputs and a valid public age recipient."
  }
}
