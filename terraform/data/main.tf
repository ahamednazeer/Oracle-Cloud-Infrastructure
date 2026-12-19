variable "data_id" { type = string }
variable "ad" { type = string }
variable "data_gb" {
  type = number
  validation {
    condition     = var.data_gb >= 50 && var.data_gb <= 150 && var.data_gb == floor(var.data_gb)
    error_message = "Reserve at least 50 GB for boot and use whole GB."
  }
}
variable "storage_measured" {
  type    = bool
  default = false
  validation {
    condition     = var.storage_measured
    error_message = "Measure the VPS database and restore requirements before sizing."
  }
}
variable "existing_volume_id" {
  description = "Only the verified current data state ID can be credited on refresh."
  type        = string
  default     = null
}
data "oci_limits_resource_availability" "storage" {
  compartment_id = var.tenancy_id
  service_name   = "block-storage"
  limit_name     = "total-free-storage-gb-regional"
}

data "oci_core_volumes" "existing" {
  compartment_id      = var.data_id
  availability_domain = var.ad
  display_name        = "${local.name}-data"
  state               = "AVAILABLE"
}
locals {
  owned = [for disk in data.oci_core_volumes.existing.volumes : disk if disk.id == var.existing_volume_id && lookup(disk.freeform_tags, "Project", "") == var.project]
}
resource "oci_core_volume" "data" {
  compartment_id      = var.data_id
  availability_domain = var.ad
  display_name        = "${local.name}-data"
  size_in_gbs         = var.data_gb
  vpus_per_gb         = 10
  freeform_tags       = local.tags
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = try(length(local.owned) == length(data.oci_core_volumes.existing.volumes) && (var.existing_volume_id == null ? length(local.owned) == 0 : length(local.owned) == 1) && var.data_gb <= data.oci_limits_resource_availability.storage.available + sum(concat([0], local.owned[*].size_in_gbs)), false)
      error_message = "Insufficient free storage, lost disk or conflicting ownership. Stop for recovery."
    }
  }
}
output "volume_id" { value = oci_core_volume.data.id }
