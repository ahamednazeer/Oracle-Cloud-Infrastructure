variable "backup" {
  description = "Data root outputs plus public encryption recipient. Never supply a decryption key."
  type        = object({ bucket = string, namespace = string, recipient = string, max_dump_bytes = number, max_bucket_bytes = number })
}
variable "host" {
  type = object({
    ad         = string
    fd         = string
    image_name = string
    shape      = string
    ocpus      = number
    memory_gb  = number
    boot_gb    = number

    ssh_public_key = string
  })
  validation {
    condition     = var.host.shape == "VM.Standard.A1.Flex" && contains([1, 2], var.host.ocpus) && var.host.memory_gb >= var.host.ocpus && var.host.memory_gb <= 12 && floor(var.host.memory_gb) == var.host.memory_gb
    error_message = "Only Always Free A1 sizing is allowed."
  }
  validation {
    condition     = var.host.boot_gb >= 50 && var.host.boot_gb <= 150 && floor(var.host.boot_gb) == var.host.boot_gb
    error_message = "Use whole GB volumes of at least 50 GB within the combined 200 GB ceiling."
  }
  validation {
    condition     = can(regex("^Canonical-Ubuntu-24\\.04-aarch64-[0-9.]+-[0-9]+$", var.host.image_name)) && can(regex("^ssh-(ed25519|rsa) [A-Za-z0-9+/=]+( [^\\r\\n]+)?$", var.host.ssh_public_key))
    error_message = "Select an exact Ubuntu 24.04 ARM64 platform image and a single OpenSSH public key."
  }
}
variable "review" {
  description = "Independent billing and storage evidence required for any real plan. Existing hours include other projected usage this month."
  type = object({
    pricing_verified = bool
    storage_measured = bool
    image_eligible   = bool
    other_ocpu_hours = number
    other_gb_hours   = number
  })
  validation {
    condition     = var.review.pricing_verified && var.review.storage_measured && var.review.image_eligible && var.review.other_ocpu_hours >= 0 && var.review.other_gb_hours >= 0 && var.review.other_ocpu_hours + 744 * var.host.ocpus <= 1500 && var.review.other_gb_hours + 744 * var.host.memory_gb <= 9000
    error_message = "Stop until pricing, measured disk sizing, image eligibility and remaining monthly A1 allowances are verified."
  }
}
variable "placement" {
  type = object({ production_id = string, data_id = string, network = object({ public_subnet_id = string, private_subnet_id = string, host_nsg_id = string, lb_nsg_id = string, vcn_id = string }) })
  validation {
    condition     = var.placement.production_id != var.placement.data_id && var.placement.network.host_nsg_id != var.placement.network.lb_nsg_id && var.placement.network.public_subnet_id != var.placement.network.private_subnet_id
    error_message = "Supply independent data and workload compartments and separate ingress and host networks."
  }
}
variable "volume_id" { type = string }
variable "existing_boot_id" {
  type    = string
  default = null
}
