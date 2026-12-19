variable "logical_backup" {
  description = "Decimal bytes. Reserve peak encrypted daily dump size, all state versions and locks, other Standard data, and headroom for growth and expiry delays."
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
      var.logical_backup.daily_bytes > 0 && var.logical_backup.state_bytes > 0 &&
      var.logical_backup.headroom_bytes > 0 &&
      var.logical_backup.standard_limit_bytes <= 10000000000 &&
      4 * var.logical_backup.daily_bytes + var.logical_backup.state_bytes + var.logical_backup.other_bytes + var.logical_backup.headroom_bytes <= var.logical_backup.standard_limit_bytes,
    false)
    error_message = "Reserve four daily dumps plus all state versions, other usage and positive headroom within the verified trial Standard limit (maximum 10 decimal GB)."
  }
}

variable "backup_instance_id" {
  description = "Leave null until workload exists. On second data plan supply only the independently verified workload.instance_id."
  type        = string
  default     = null
  validation {
    condition     = var.backup_instance_id == null || can(regex("^ocid1[.]instance[.][a-z0-9-]+[.][a-z0-9-]+[.][a-zA-Z0-9]+$", var.backup_instance_id))
    error_message = "Provide exactly one regional compute instance OCID."
  }
}

locals {
  writer_count = var.backup_instance_id == null ? 0 : 1
  writer_name  = "${local.name}-backup-writer"
}

data "oci_objectstorage_namespace" "account" {
  compartment_id = var.tenancy_id
}

resource "oci_objectstorage_bucket" "logical" {
  compartment_id = var.data_id
  namespace      = data.oci_objectstorage_namespace.account.namespace
  name           = "${local.name}-logical"
  access_type    = "NoPublicAccess"
  versioning     = "Disabled"
  storage_tier   = "Standard"
  freeform_tags  = local.tags
  lifecycle {
    prevent_destroy = true
    precondition {
      condition     = can(regex("^ocid1[.]compartment[.][a-z0-9.-]+$", var.data_id)) && can(regex("^[a-z0-9-]+$", var.region))
      error_message = "Use a dedicated data compartment OCID and the home region identifier."
    }
  }
}

resource "oci_identity_policy" "expiry" {
  compartment_id = var.data_id
  name           = "${local.name}-logical-expiry"
  description    = "Regional lifecycle deletion for the dedicated logical backup bucket."
  freeform_tags  = local.tags
  statements = [for permission in ["BUCKET_INSPECT", "BUCKET_READ", "OBJECT_INSPECT", "OBJECT_DELETE"] :
    "Allow service objectstorage-${var.region} to manage object-family in compartment id ${var.data_id} where all {target.bucket.name='${oci_objectstorage_bucket.logical.name}',request.permission='${permission}'}"
  ]
}

resource "oci_objectstorage_object_lifecycle_policy" "logical" {
  depends_on = [oci_identity_policy.expiry]
  namespace  = oci_objectstorage_bucket.logical.namespace
  bucket     = oci_objectstorage_bucket.logical.name
  rules {
    name        = "expire-daily-dumps"
    action      = "DELETE"
    target      = "objects"
    time_amount = 3
    time_unit   = "DAYS"
    is_enabled  = true
  }
}

resource "oci_identity_dynamic_group" "writer" {
  count          = local.writer_count
  compartment_id = var.tenancy_id
  name           = local.writer_name
  matching_rule  = "ALL {instance.id = '${var.backup_instance_id}'}"
  description    = "One workload instance for encrypted database uploads."
  freeform_tags  = local.tags
}

resource "oci_identity_policy" "writer" {
  count          = local.writer_count
  compartment_id = var.data_id
  name           = local.writer_name
  description    = "List inventory for byte checks and create unique logical backups only."
  freeform_tags  = local.tags
  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.writer[count.index].name} to inspect objects in compartment id ${var.data_id} where target.bucket.name='${oci_objectstorage_bucket.logical.name}'",
    "Allow dynamic-group ${oci_identity_dynamic_group.writer[count.index].name} to manage objects in compartment id ${var.data_id} where all {target.bucket.name='${oci_objectstorage_bucket.logical.name}',target.object.name='logical/*',request.permission='OBJECT_CREATE'}"
  ]
}

output "backup_bucket" { value = oci_objectstorage_bucket.logical.name }
output "backup_namespace" { value = oci_objectstorage_bucket.logical.namespace }
output "max_bucket_bytes" { value = 4 * var.logical_backup.daily_bytes }
output "max_dump_bytes" { value = var.logical_backup.daily_bytes }
