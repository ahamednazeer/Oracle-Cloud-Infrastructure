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
data "oci_core_volume" "retained" { volume_id = var.volume_id }
data "oci_core_subnet" "selected" {
  for_each  = { host = var.placement.network.private_subnet_id, edge = var.placement.network.public_subnet_id }
  subnet_id = each.value
  lifecycle {
    postcondition {
      condition     = self.vcn_id == var.placement.network.vcn_id && self.prohibit_public_ip_on_vnic == (each.key == "host")
      error_message = "Foundation VCN or subnet exposure mismatch."
    }
  }
}
locals {
  disk        = data.oci_core_volume.retained
  boot_credit = [for b in data.oci_core_boot_volumes.current.boot_volumes : b.size_in_gbs if b.id == var.existing_boot_id && b.state == "AVAILABLE"]
}
module "host" {
  backup         = merge(var.backup, { region = var.region })
  source         = "../modules/host"
  compartment_id = var.placement.production_id
  name           = local.name
  tags           = local.tags
  host           = var.host
  image_id       = one(data.oci_core_images.approved.images).id
  subnet_id      = data.oci_core_subnet.selected["host"].id
  nsg_id         = var.placement.network.host_nsg_id
  volume_id      = local.disk.id
}
module "ingress" {
  source           = "../modules/ingress"
  compartment_id   = var.placement.production_id
  name             = local.name
  tags             = local.tags
  public_subnet_id = data.oci_core_subnet.selected["edge"].id
  lb_nsg_id        = var.placement.network.lb_nsg_id
  backend_ip       = module.host.private_ip
}
output "instance_id" {
  value = module.host.instance_id
  precondition {
    condition     = contains(data.oci_identity_fault_domains.placement.fault_domains[*].name, var.host.fd) && local.disk.availability_domain == var.host.ad && local.disk.compartment_id == var.placement.data_id && local.disk.state == "AVAILABLE" && local.disk.display_name == "${local.name}-data"
    error_message = "Wrong domain or data volume ownership."
  }
  precondition {
    condition     = try(local.disk.size_in_gbs + var.host.boot_gb <= 200 && var.host.boot_gb <= data.oci_limits_resource_availability.storage.available + sum(concat([0], local.boot_credit)), false)
    error_message = "Insufficient remaining free boot capacity."
  }
}
output "public_ip" { value = module.ingress.public_ip }
