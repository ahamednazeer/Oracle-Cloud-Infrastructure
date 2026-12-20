output "volume_id" {
  description = "OCID of the retained Always Free block volume."
  value       = oci_core_volume.data.id
}

output "backup_bucket" {
  description = "Name of the private Standard Object Storage bucket for encrypted logical backups."
  value       = oci_objectstorage_bucket.logical.name
}

output "backup_namespace" {
  description = "OCI Object Storage namespace for the logical backup bucket."
  value       = oci_objectstorage_bucket.logical.namespace
}

output "max_dump_bytes" {
  description = "Maximum allowed size in bytes of a single encrypted daily dump."
  value       = var.logical_backup.daily_bytes
}

output "max_bucket_bytes" {
  description = "Maximum allowed total bytes in the logical backup bucket (4 daily dumps)."
  value       = 4 * var.logical_backup.daily_bytes
}
