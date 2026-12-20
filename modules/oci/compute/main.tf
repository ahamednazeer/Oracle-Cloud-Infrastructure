locals {
  bootstrap = templatefile("${path.module}/bootstrap.yaml", {
    settings = var.backup
    files = {
      for f in ["logical.py", "logical-backup.timer", "logical-backup.service"] :
      f => filebase64("${path.module}/backup/${f}")
    }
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
    assign_private_dns_record = true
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
