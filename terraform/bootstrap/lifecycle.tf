resource "oci_identity_policy" "lifecycle" {
  compartment_id = var.state_compartment_id
  name           = "${local.name}-state-lifecycle"
  description    = "Permit regional Object Storage lifecycle processing on the dedicated state bucket."
  freeform_tags  = local.tags
  statements = [for permission in ["BUCKET_INSPECT", "BUCKET_READ", "OBJECT_INSPECT", "OBJECT_DELETE", "OBJECT_VERSION_DELETE"] :
    "Allow service objectstorage-${var.region} to manage object-family in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',request.permission='${permission}'}"
  ]
}

# Dedicated state bucket. Never expire current objects or active locks.
resource "oci_objectstorage_object_lifecycle_policy" "state" {
  depends_on = [oci_identity_policy.lifecycle]
  namespace  = oci_objectstorage_bucket.state.namespace
  bucket     = oci_objectstorage_bucket.state.name
  rules {
    name        = "expire-old-versions"
    action      = "DELETE"
    target      = "previous-object-versions"
    time_amount = 30
    time_unit   = "DAYS"
    is_enabled  = true
  }
  rules {
    name        = "abort-incomplete-uploads"
    action      = "ABORT"
    target      = "multipart-uploads"
    time_amount = 7
    time_unit   = "DAYS"
    is_enabled  = true
  }
}
