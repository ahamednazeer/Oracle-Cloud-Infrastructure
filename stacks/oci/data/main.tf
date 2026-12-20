locals {
  name = "${var.project}-${var.environment}"
  tags = merge(var.tags, {
    Project            = var.project
    Environment        = var.environment
    ManagedBy          = "Terraform"
    Component          = "data"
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

module "database" {
  source             = "../../../modules/oci/database"
  tenancy_id         = var.tenancy_id
  compartment_id     = var.data_id
  region             = var.region
  name               = local.name
  project            = var.project
  tags               = local.tags
  ad                 = var.ad
  data_gb            = var.data_gb
  backup_days        = var.backup_days
  existing_volume_id = var.existing_volume_id
  backup_instance_id = var.backup_instance_id
  logical_backup     = var.logical_backup
}
