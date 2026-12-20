output "volume_id" {
  description = "OCID of the retained block volume."
  value       = module.database.volume_id
}

output "backup_bucket" {
  description = "Private Object Storage bucket name for encrypted logical backups."
  value       = module.database.backup_bucket
}

output "backup_namespace" {
  description = "Object Storage namespace for the logical backup bucket."
  value       = module.database.backup_namespace
}

output "max_dump_bytes" {
  description = "Maximum single encrypted dump size in bytes."
  value       = module.database.max_dump_bytes
}

output "max_bucket_bytes" {
  description = "Maximum total bytes allowed in the logical backup bucket."
  value       = module.database.max_bucket_bytes
}
