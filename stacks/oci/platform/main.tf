locals {
  name = "${var.project}-${var.environment}"
  tags = merge(var.tags, {
    Project            = var.project
    Environment        = var.environment
    ManagedBy          = "Terraform"
    Component          = "platform"
    CostProfile        = "always-free"
    DataClassification = "restricted"
  })
}

# tflint-ignore: terraform_unused_declarations
data "oci_identity_region_subscriptions" "account" {
  tenancy_id = var.tenancy_id

  lifecycle {
    postcondition {
      condition     = contains([for r in self.region_subscriptions : r.region_name if r.is_home_region], var.region)
      error_message = "Only the tenancy home region is permitted."
    }
  }
}

resource "oci_identity_compartment" "project" {
  compartment_id = var.tenancy_id
  name           = local.name
  description    = "Project boundary for ${local.name}"
  freeform_tags  = local.tags
  enable_delete  = false

  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_identity_compartment" "scope" {
  for_each       = toset(["platform", "production", "data"])
  compartment_id = oci_identity_compartment.project.id
  name           = "${local.name}-${each.key}"
  description    = "Ownership boundary for ${each.key}"
  freeform_tags  = local.tags
  enable_delete  = false

  lifecycle {
    prevent_destroy = true
  }
}

module "networking" {
  source            = "../../../modules/oci/networking"
  compartment_id    = oci_identity_compartment.scope["platform"].id
  name              = local.name
  dns_label         = var.network.dns_label
  tags              = local.tags
  vcn_cidr          = var.network.vcn_cidr
  public_cidr       = var.network.public_cidr
  private_cidr      = var.network.private_cidr
  admin_cidr        = var.network.admin_cidr
  feed_port         = var.network.feed_port
  allow_http_egress = var.network.allow_http_egress
  bastion_ttl       = var.network.bastion_ttl
}

module "security" {
  source     = "../../../modules/oci/security"
  tenancy_id = var.tenancy_id
  name       = local.name
  tags       = local.tags
  compartments = {
    project    = oci_identity_compartment.project.id
    platform   = oci_identity_compartment.scope["platform"].id
    production = oci_identity_compartment.scope["production"].id
    data       = oci_identity_compartment.scope["data"].id
  }
  groups           = var.groups
  bastion_id       = module.networking.bastion_id
  private_cidr     = var.network.private_cidr
  billing_currency = var.billing_currency
  budget_amount    = var.budget_amount
  alert_email      = var.alert_email
}
