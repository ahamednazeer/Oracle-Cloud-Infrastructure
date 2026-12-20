data "oci_limits_resource_availability" "storage" {
  compartment_id = var.tenancy_id
  service_name   = "block-storage"
  limit_name     = "total-free-storage-gb-regional"
}

data "oci_core_volumes" "existing" {
  compartment_id      = var.compartment_id
  availability_domain = var.ad
  display_name        = "${var.name}-data"
  state               = "AVAILABLE"
}

data "oci_objectstorage_namespace" "account" {
  compartment_id = var.tenancy_id
}

locals {
  owned = [
    for disk in data.oci_core_volumes.existing.volumes :
    disk if disk.id == var.existing_volume_id && lookup(disk.freeform_tags, "Project", "") == var.project
  ]
  writer_count = var.backup_instance_id == null ? 0 : 1
  writer_name  = "${var.name}-backup-writer"
}

resource "oci_core_volume" "data" {
  compartment_id      = var.compartment_id
  availability_domain = var.ad
  display_name        = "${var.name}-data"
  size_in_gbs         = var.data_gb
  vpus_per_gb         = 10
  freeform_tags       = var.tags

  lifecycle {
    prevent_destroy = true

    precondition {
      condition     = try(length(local.owned) == length(data.oci_core_volumes.existing.volumes) && (var.existing_volume_id == null ? length(local.owned) == 0 : length(local.owned) == 1) && var.data_gb <= data.oci_limits_resource_availability.storage.available + sum(concat([0], local.owned[*].size_in_gbs)), false)
      error_message = "Insufficient free storage, lost disk, or conflicting ownership. Stop for recovery."
    }
  }
}

resource "oci_core_volume_backup_policy" "daily" {
  compartment_id = var.compartment_id
  display_name   = "${var.name}-daily"
  freeform_tags  = var.tags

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

resource "oci_objectstorage_bucket" "logical" {
  compartment_id = var.compartment_id
  namespace      = data.oci_objectstorage_namespace.account.namespace
  name           = "${var.name}-logical"
  access_type    = "NoPublicAccess"
  versioning     = "Disabled"
  storage_tier   = "Standard"
  freeform_tags  = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_identity_policy" "expiry" {
  compartment_id = var.compartment_id
  name           = "${var.name}-logical-expiry"
  description    = "Regional lifecycle deletion for the dedicated logical backup bucket."
  freeform_tags  = var.tags
  statements = [
    for permission in ["BUCKET_INSPECT", "BUCKET_READ", "OBJECT_INSPECT", "OBJECT_DELETE"] :
    "Allow service objectstorage-${var.region} to manage object-family in compartment id ${var.compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.logical.name}',request.permission='${permission}'}"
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
  description    = "Single workload instance permitted to upload encrypted logical database dumps."
  freeform_tags  = var.tags
}

resource "oci_identity_policy" "writer" {
  count          = local.writer_count
  compartment_id = var.compartment_id
  name           = local.writer_name
  description    = "List inventory for byte checks and create unique encrypted logical backups only."
  freeform_tags  = var.tags
  statements = [
    "Allow dynamic-group ${oci_identity_dynamic_group.writer[count.index].name} to inspect objects in compartment id ${var.compartment_id} where target.bucket.name='${oci_objectstorage_bucket.logical.name}'",
    "Allow dynamic-group ${oci_identity_dynamic_group.writer[count.index].name} to manage objects in compartment id ${var.compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.logical.name}',target.object.name='logical/*',request.permission='OBJECT_CREATE'}"
  ]
}
