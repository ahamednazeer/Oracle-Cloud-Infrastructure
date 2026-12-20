locals {
  name = "${var.project}-${var.environment}"
  tags = merge(var.tags, {
    Project            = var.project
    Environment        = var.environment
    ManagedBy          = "Terraform"
    Component          = "application"
    CostProfile        = "always-free"
    DataClassification = "restricted"
  })

  use_platform_state = var.placement == null && var.state_bucket != null && var.state_namespace != null
  use_data_state     = (var.volume_id == null || var.backup == null) && var.state_bucket != null && var.state_namespace != null

  placement = var.placement != null ? var.placement : {
    production_id = data.terraform_remote_state.platform[0].outputs.placement.production_id
    data_id       = data.terraform_remote_state.platform[0].outputs.placement.data_id
    network = {
      vcn_id            = data.terraform_remote_state.platform[0].outputs.placement.network.vcn_id
      public_subnet_id  = data.terraform_remote_state.platform[0].outputs.placement.network.public_subnet_id
      private_subnet_id = data.terraform_remote_state.platform[0].outputs.placement.network.private_subnet_id
      host_nsg_id       = data.terraform_remote_state.platform[0].outputs.placement.network.host_nsg_id
      lb_nsg_id         = data.terraform_remote_state.platform[0].outputs.placement.network.lb_nsg_id
    }
  }
  volume_id = var.volume_id != null ? var.volume_id : data.terraform_remote_state.data[0].outputs.volume_id
  ad        = var.host.ad != null ? var.host.ad : data.oci_identity_availability_domains.home[0].availability_domains[0].name

  backup = var.backup != null ? var.backup : {
    bucket           = data.terraform_remote_state.data[0].outputs.backup_bucket
    namespace        = data.terraform_remote_state.data[0].outputs.backup_namespace
    recipient        = var.backup_recipient
    max_dump_bytes   = data.terraform_remote_state.data[0].outputs.max_dump_bytes
    max_bucket_bytes = data.terraform_remote_state.data[0].outputs.max_bucket_bytes
  }

  disk        = data.oci_core_volume.retained
  boot_credit = [for b in data.oci_core_boot_volumes.current.boot_volumes : b.size_in_gbs if b.id == var.existing_boot_id && b.state == "AVAILABLE"]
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
  count          = var.host.ad == null ? 1 : 0
  compartment_id = var.tenancy_id
}

data "terraform_remote_state" "platform" {
  count   = local.use_platform_state ? 1 : 0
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

data "terraform_remote_state" "data" {
  count   = local.use_data_state ? 1 : 0
  backend = "oci"
  config = {
    auth                = "SecurityToken"
    config_file_profile = var.profile
    region              = var.region
    bucket              = var.state_bucket
    namespace           = var.state_namespace
    key                 = "${local.name}/data/terraform.tfstate"
  }
}

data "oci_identity_fault_domains" "placement" {
  compartment_id      = var.tenancy_id
  availability_domain = local.ad
}

data "oci_core_images" "approved" {
  compartment_id = var.tenancy_id
  display_name   = var.host.image_name
  shape          = var.host.shape
  state          = "AVAILABLE"
}

data "oci_limits_resource_availability" "storage" {
  compartment_id = var.tenancy_id
  service_name   = "block-storage"
  limit_name     = "total-free-storage-gb-regional"
}

data "oci_core_boot_volumes" "current" {
  compartment_id      = local.placement.production_id
  availability_domain = local.ad
}

data "oci_core_volume" "retained" {
  volume_id = local.volume_id
}

data "oci_core_subnet" "selected" {
  for_each  = { host = local.placement.network.private_subnet_id, edge = local.placement.network.public_subnet_id }
  subnet_id = each.value

  lifecycle {
    postcondition {
      condition     = self.vcn_id == local.placement.network.vcn_id && self.prohibit_public_ip_on_vnic == (each.key == "host")
      error_message = "Platform VCN or subnet exposure mismatch."
    }
  }
}

module "compute" {
  source         = "../../../modules/oci/compute"
  compartment_id = local.placement.production_id
  name           = local.name
  tags           = local.tags
  host = {
    ad             = local.ad
    fd             = var.host.fd
    shape          = var.host.shape
    ocpus          = var.host.ocpus
    memory_gb      = var.host.memory_gb
    boot_gb        = var.host.boot_gb
    ssh_public_key = var.host.ssh_public_key
  }
  image_id  = one(data.oci_core_images.approved.images).id
  subnet_id = data.oci_core_subnet.selected["host"].id
  nsg_id    = local.placement.network.host_nsg_id
  volume_id = local.disk.id
  backup    = merge(local.backup, { region = var.region })
}

module "load_balancer" {
  source           = "../../../modules/oci/load-balancer"
  compartment_id   = local.placement.production_id
  name             = local.name
  tags             = local.tags
  public_subnet_id = data.oci_core_subnet.selected["edge"].id
  lb_nsg_id        = local.placement.network.lb_nsg_id
  backend_ip       = module.compute.private_ip
}
