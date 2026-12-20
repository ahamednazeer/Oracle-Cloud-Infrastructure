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

data "oci_identity_fault_domains" "placement" {
  compartment_id      = var.tenancy_id
  availability_domain = var.host.ad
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
  compartment_id      = var.placement.production_id
  availability_domain = var.host.ad
}

data "oci_core_volume" "retained" {
  volume_id = var.volume_id
}

data "oci_core_subnet" "selected" {
  for_each  = { host = var.placement.network.private_subnet_id, edge = var.placement.network.public_subnet_id }
  subnet_id = each.value

  lifecycle {
    postcondition {
      condition     = self.vcn_id == var.placement.network.vcn_id && self.prohibit_public_ip_on_vnic == (each.key == "host")
      error_message = "Platform VCN or subnet exposure mismatch."
    }
  }
}

module "compute" {
  source         = "../../../modules/oci/compute"
  compartment_id = var.placement.production_id
  name           = local.name
  tags           = local.tags
  host = {
    ad             = var.host.ad
    fd             = var.host.fd
    shape          = var.host.shape
    ocpus          = var.host.ocpus
    memory_gb      = var.host.memory_gb
    boot_gb        = var.host.boot_gb
    ssh_public_key = var.host.ssh_public_key
  }
  image_id  = one(data.oci_core_images.approved.images).id
  subnet_id = data.oci_core_subnet.selected["host"].id
  nsg_id    = var.placement.network.host_nsg_id
  volume_id = local.disk.id
  backup    = merge(var.backup, { region = var.region })
}

module "load_balancer" {
  source           = "../../../modules/oci/load-balancer"
  compartment_id   = var.placement.production_id
  name             = local.name
  tags             = local.tags
  public_subnet_id = data.oci_core_subnet.selected["edge"].id
  lb_nsg_id        = var.placement.network.lb_nsg_id
  backend_ip       = module.compute.private_ip
}
