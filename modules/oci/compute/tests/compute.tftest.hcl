mock_provider "oci" {}

variables {
  compartment_id = "ocid1.compartment.oc1..production"
  name           = "app-prod"
  tags           = { Project = "app", Environment = "prod" }
  image_id       = "ocid1.image.oc1.ap-hyderabad-1.ubuntu"
  subnet_id      = "ocid1.subnet.oc1.ap-hyderabad-1.private"
  nsg_id         = "ocid1.networksecuritygroup.oc1.ap-hyderabad-1.host"
  volume_id      = "ocid1.volume.oc1.ap-hyderabad-1.data"
  host = {
    ad             = "AD-1"
    fd             = "FAULT-DOMAIN-1"
    shape          = "VM.Standard.A1.Flex"
    ocpus          = 2
    memory_gb      = 12
    boot_gb        = 50
    ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTerraformUnitTestOnly ops@example"
  }
  backup = {
    bucket           = "app-prod-logical"
    namespace        = "example-ns"
    region           = "ap-hyderabad-1"
    recipient        = "age1ql3z7hjy54pw3hyww5ayyfg7zqgvc7w3j2elw8zmrj2kg5sfn9aqmcac8p"
    max_dump_bytes   = 500000000
    max_bucket_bytes = 2000000000
  }
}

run "hardened_private_a1_host" {
  command = plan

  assert {
    condition     = oci_core_instance.app.create_vnic_details[0].assign_public_ip == "false"
    error_message = "Compute host must not receive a public IP."
  }

  assert {
    condition     = oci_core_instance.app.instance_options[0].are_legacy_imds_endpoints_disabled == true
    error_message = "Legacy IMDSv1 endpoints must be disabled."
  }

  assert {
    condition     = oci_core_instance.app.is_pv_encryption_in_transit_enabled == true
    error_message = "In-transit PV encryption must be enabled."
  }
}

run "reject_paid_compute_shape" {
  command = plan

  variables {
    host = {
      ad             = "AD-1"
      fd             = "FAULT-DOMAIN-1"
      shape          = "VM.Standard.E4.Flex"
      ocpus          = 2
      memory_gb      = 12
      boot_gb        = 50
      ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTerraformUnitTestOnly ops@example"
    }
  }

  expect_failures = [var.host]
}
