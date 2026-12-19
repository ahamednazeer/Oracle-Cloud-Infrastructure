# Use an existing administrative compartment. This root never uses its own bucket.
variable "state_compartment_id" {
  type = string
  validation {
    condition     = var.state_compartment_id == var.tenancy_id || startswith(var.state_compartment_id, "ocid1.compartment.")
    error_message = "Select the approved administrative compartment."
  }
}
variable "bucket_name" {
  type = string
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9-]{2,62}$", var.bucket_name))
    error_message = "Choose a unique lowercase state bucket name."
  }
}
variable "state_groups" {
  type = map(object({ planner = string, writer = string }))
  validation {
    condition     = toset(keys(var.state_groups)) == toset(["foundation", "data", "workload"]) && length(distinct(flatten([for g in values(var.state_groups) : values(g)]))) == 6 && alltrue([for id in flatten([for g in values(var.state_groups) : values(g)]) : can(regex("^ocid1\\.group\\.[A-Za-z0-9.]+$", id))])
    error_message = "Supply distinct planner and writer group OCIDs per root."
  }
}
data "oci_objectstorage_namespace" "current" { compartment_id = var.tenancy_id }
resource "oci_objectstorage_bucket" "state" {
  compartment_id = var.state_compartment_id
  namespace      = data.oci_objectstorage_namespace.current.namespace
  name           = var.bucket_name
  access_type    = "NoPublicAccess"
  versioning     = "Enabled"
  storage_tier   = "Standard"
  freeform_tags  = local.tags
  lifecycle { prevent_destroy = true }
}
locals {
  keys = { for root in keys(var.state_groups) : root => "${local.name}/${root}/terraform.tfstate" }
}
resource "oci_identity_policy" "state" {
  for_each       = var.state_groups
  compartment_id = var.state_compartment_id
  name           = "${local.name}-state-${each.key}"
  description    = "Read state and acquire locks. Only writers can change state."
  freeform_tags  = local.tags
  statements = flatten([for role, id in each.value : [
    "Allow group id ${id} to read objects in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',target.object.name='${local.keys[each.key]}'}",
    "Allow group id ${id} to manage objects in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',target.object.name='${local.keys[each.key]}.lock',request.permission!='OBJECT_VERSION_DELETE'}",
    role == "writer" ? "Allow group id ${id} to manage objects in compartment id ${var.state_compartment_id} where all {target.bucket.name='${oci_objectstorage_bucket.state.name}',target.object.name='${local.keys[each.key]}',request.permission!='OBJECT_VERSION_DELETE'}" : "Allow group id ${id} to inspect objects in compartment id ${var.state_compartment_id} where target.bucket.name='${oci_objectstorage_bucket.state.name}'"
  ]])
}
output "backend" {
  value = { bucket = oci_objectstorage_bucket.state.name, namespace = data.oci_objectstorage_namespace.current.namespace, keys = local.keys, region = var.region }
}
