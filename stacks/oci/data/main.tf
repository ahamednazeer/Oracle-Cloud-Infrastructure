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
  use_remote_state = var.state_bucket != null && var.state_namespace != null
  data_id          = var.data_id != null ? var.data_id : data.terraform_remote_state.platform[0].outputs.placement.data_id
  production_id    = var.data_id == null && local.use_remote_state ? data.terraform_remote_state.platform[0].outputs.placement.production_id : null
  ad               = var.ad != null ? var.ad : data.oci_identity_availability_domains.home[0].availability_domains[0].name

  self_state_key    = "${local.name}/data/terraform.tfstate"
  self_state_exists = local.use_remote_state ? contains([for o in data.oci_objectstorage_objects.state_check[0].objects : o.name], local.self_state_key) : false

  existing_volume_id = var.existing_volume_id != null ? var.existing_volume_id : (
    local.self_state_exists ? try(data.terraform_remote_state.self[0].outputs.volume_id, null) : null
  )
  discovered_instances = local.production_id != null ? data.oci_core_instances.workload[0].instances : []
  backup_instance_id = var.backup_instance_id != null ? var.backup_instance_id : (
    length(local.discovered_instances) == 1 ? local.discovered_instances[0].id : null
  )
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

data "oci_identity_availability_domains" "home" {
  count          = var.ad == null ? 1 : 0
  compartment_id = var.tenancy_id
}

data "terraform_remote_state" "platform" {
  count   = var.data_id == null && local.use_remote_state ? 1 : 0
  backend = "oci"
  config = {
    auth                = "SecurityToken"
    config_file_profile = var.profile
    region              = var.region
    bucket              = var.state_bucket
    namespace           = var.state_namespace
    key                 = "${local.name}/platform/terraform.tfstate"
  }
}

data "oci_objectstorage_objects" "state_check" {
  count     = var.existing_volume_id == null && local.use_remote_state ? 1 : 0
  namespace = var.state_namespace
  bucket    = var.state_bucket
  prefix    = "${local.name}/data/"
}

data "terraform_remote_state" "self" {
  count   = var.existing_volume_id == null && local.self_state_exists ? 1 : 0
  backend = "oci"
  config = {
    auth                = "SecurityToken"
    config_file_profile = var.profile
    region              = var.region
    bucket              = var.state_bucket
    namespace           = var.state_namespace
    key                 = local.self_state_key
  }
}

data "oci_core_instances" "workload" {
  count          = var.backup_instance_id == null && local.production_id != null ? 1 : 0
  compartment_id = local.production_id
  display_name   = "${local.name}-app"
  state          = "RUNNING"
}

module "database" {
  source             = "../../../modules/oci/database"
  tenancy_id         = var.tenancy_id
  compartment_id     = local.data_id
  region             = var.region
  name               = local.name
  project            = var.project
  tags               = local.tags
  ad                 = local.ad
  data_gb            = var.data_gb
  backup_days        = var.backup_days
  existing_volume_id = local.existing_volume_id
  backup_instance_id = local.backup_instance_id
  logical_backup     = var.logical_backup
}
