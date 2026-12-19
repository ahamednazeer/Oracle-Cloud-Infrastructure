terraform {
  required_providers {
    oci = { source = "oracle/oci" }
  }
}
variable "compartment_id" { type = string }
variable "name" { type = string }
variable "tags" { type = map(string) }
variable "host" {
  type = object({ ad = string, fd = string, shape = string, ocpus = number, memory_gb = number, boot_gb = number, ssh_public_key = string })
}
variable "image_id" { type = string }
variable "subnet_id" { type = string }
variable "nsg_id" { type = string }
variable "volume_id" { type = string }
variable "backup" {
  type     = object({ bucket = string, namespace = string, region = string, recipient = string, max_dump_bytes = number, max_bucket_bytes = number })
  nullable = false
  validation {
    condition     = alltrue([for value in [var.backup.bucket, var.backup.namespace, var.backup.region] : can(regex("^[a-zA-Z0-9_-]+$", value))]) && can(regex("^age1[a-z0-9]{58}$", var.backup.recipient)) && var.backup.max_dump_bytes > 0 && var.backup.max_dump_bytes == floor(var.backup.max_dump_bytes) && var.backup.max_bucket_bytes == 4 * var.backup.max_dump_bytes && var.backup.max_bucket_bytes < 10000000000
    error_message = "Require bounded data-root outputs and a public age recipient."
  }
}
locals {
  bootstrap = templatefile("${path.module}/bootstrap.yaml", {
    settings = var.backup
    files    = { for f in ["logical.py", "logical-backup.timer", "logical-backup.service"] : f => filebase64("${path.module}/backup/${f}") }
  })
}
resource "oci_core_instance" "app" {
  availability_domain = var.host.ad
  fault_domain        = var.host.fd
  compartment_id      = var.compartment_id
  display_name        = "${var.name}-app"
  freeform_tags       = var.tags
  shape               = var.host.shape
  shape_config {
    ocpus         = var.host.ocpus
    memory_in_gbs = var.host.memory_gb
  }
  source_details {
    source_type             = "image"
    source_id               = var.image_id
    boot_volume_size_in_gbs = var.host.boot_gb
    boot_volume_vpus_per_gb = 10
  }
  is_pv_encryption_in_transit_enabled = true
  instance_options {
    are_legacy_imds_endpoints_disabled = true
  }
  create_vnic_details {
    subnet_id                 = var.subnet_id
    nsg_ids                   = [var.nsg_id]
    assign_public_ip          = false
    assign_private_dns_record = false
  }
  metadata = {
    ssh_authorized_keys = var.host.ssh_public_key
    user_data           = base64gzip(local.bootstrap)
  }

}
resource "oci_core_volume_attachment" "data" {
  attachment_type                     = "paravirtualized"
  instance_id                         = oci_core_instance.app.id
  volume_id                           = var.volume_id
  is_pv_encryption_in_transit_enabled = true
  is_shareable                        = false

}
output "instance_id" { value = oci_core_instance.app.id }
output "private_ip" { value = oci_core_instance.app.private_ip }
