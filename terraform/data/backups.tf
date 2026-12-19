# Daily, same-region only. Leave room for overlapping expiration and boot backups.
variable "backup_days" {
  type     = number
  default  = 3
  nullable = false
  validation {
    condition     = contains([1, 2, 3], var.backup_days)
    error_message = "Select one to three days within the shared five-backup allowance."
  }
}
resource "oci_core_volume_backup_policy" "daily" {
  compartment_id = var.data_id
  display_name   = "${local.name}-daily"
  freeform_tags  = local.tags
  schedules {
    period            = "ONE_DAY"
    backup_type       = "INCREMENTAL"
    retention_seconds = var.backup_days * 86400
    time_zone         = "UTC"
    hour_of_day       = 21
  }
}
resource "oci_core_volume_backup_policy_assignment" "daily" {
  asset_id  = oci_core_volume.data.id
  policy_id = oci_core_volume_backup_policy.daily.id
}
