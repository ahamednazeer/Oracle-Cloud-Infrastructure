locals {
  name = "${var.project}-${var.environment}"
  tags = merge(var.tags, {
    Project            = var.project
    Environment        = var.environment
    ManagedBy          = "Terraform"
    Component          = "bootstrap"
    CostProfile        = "always-free"
    DataClassification = "restricted"
  })
  keys      = { for stack in keys(var.state_groups) : stack => "${local.name}/${stack}/terraform.tfstate" }
  namespace = var.namespace != null ? var.namespace : data.oci_objectstorage_namespace.current[0].namespace
}

# tflint-ignore: terraform_unused_declarations
data "oci_identity_region_subscriptions" "account" {
  tenancy_id = var.tenancy_id

  lifecycle {
    postcondition {
      condition     = contains([for r in self.region_subscriptions : r.region_name if r.is_home_region], var.region)
      error_message = "Only the tenancy home region is permitted for Always Free bootstrap."
    }
  }
}

data "oci_objectstorage_namespace" "current" {
  count          = var.namespace == null ? 1 : 0
  compartment_id = var.tenancy_id
}

resource "oci_objectstorage_bucket" "state" {
  compartment_id = var.state_compartment_id
  namespace      = local.namespace
  name           = var.bucket_name
  access_type    = "NoPublicAccess"
  versioning     = "Enabled"
  storage_tier   = "Standard"
  freeform_tags  = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_identity_policy" "lifecycle" {
  compartment_id = var.state_compartment_id
  name           = "${local.name}-state-lifecycle"
  description    = "Permit regional Object Storage lifecycle processing on the dedicated state bucket."
  freeform_tags  = local.tags
  statements = [
    for permission in ["BUCKET_INSPECT", "BUCKET_READ", "OBJECT_INSPECT", "OBJECT_DELETE", "OBJECT_VERSION_DELETE"] :
    "Allow service objectstorage-${var.region} to manage object-family in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',request.permission='${permission}'}"
  ]
}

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

resource "oci_identity_policy" "state" {
  for_each       = var.state_groups
  compartment_id = var.state_compartment_id
  name           = "${local.name}-state-${each.key}"
  description    = "Read state and acquire locks. Only writers can modify ${each.key} state."
  freeform_tags  = local.tags
  statements = flatten([
    for role, id in each.value : [
      "Allow group id ${id} to read objects in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',target.object.name='${local.keys[each.key]}'}",
      "Allow group id ${id} to manage objects in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',target.object.name='${local.keys[each.key]}.lock',request.permission!='OBJECT_VERSION_DELETE'}",
      role == "writer" ?
      "Allow group id ${id} to manage objects in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',target.object.name='${local.keys[each.key]}',request.permission!='OBJECT_VERSION_DELETE'}" :
      "Allow group id ${id} to inspect objects in compartment id ${var.state_compartment_id} where target.bucket.name='${oci_objectstorage_bucket.state.name}'"
    ]
  ])
}
