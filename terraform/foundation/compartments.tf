locals {
  name = "${var.project}-${var.environment}"
  tags = merge(var.tags, { Project = var.project, Environment = var.environment, ManagedBy = "Terraform", Component = "foundation", CostProfile = "always-free", DataClassification = "restricted" })
}
data "oci_identity_region_subscriptions" "account" {
  tenancy_id = var.tenancy_id
  lifecycle {
    postcondition {
      condition     = contains([for r in self.region_subscriptions : r.region_name if r.is_home_region], var.region)
      error_message = "Only the tenancy home region is permitted."
    }
  }
}
variable "tenancy_id" {
  type = string
  validation {
    condition     = can(regex("^ocid1\\.tenancy\\.", var.tenancy_id))
    error_message = "Supply the tenancy OCID locally."
  }
}
variable "region" {
  type     = string
  nullable = false
}
variable "profile" {
  type     = string
  nullable = false
  validation {
    condition     = length(trimspace(var.profile)) > 0
    error_message = "Use a local security token profile."
  }
}
variable "project" {
  type = string
}
variable "environment" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,29}$", var.environment)) && can(regex("^[a-z][a-z0-9-]{1,29}$", var.project))
    error_message = "Use short lowercase project and environment names."
  }
}
variable "tags" {
  type    = map(string)
  default = {}
}

resource "oci_identity_compartment" "project" {
  compartment_id = var.tenancy_id
  name           = local.name
  description    = "Project boundary for ${local.name}"
  freeform_tags  = local.tags
  enable_delete  = false
  lifecycle { prevent_destroy = true }
}
resource "oci_identity_compartment" "scope" {
  for_each       = toset(["platform", "production", "data"])
  compartment_id = oci_identity_compartment.project.id
  name           = "${local.name}-${each.key}"
  description    = "Ownership boundary for ${each.key}"
  freeform_tags  = local.tags
  enable_delete  = false
  lifecycle { prevent_destroy = true }
}
