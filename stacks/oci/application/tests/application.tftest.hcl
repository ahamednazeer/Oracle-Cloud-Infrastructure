mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = {
      region_subscriptions = [{
        region_name    = "ap-hyderabad-1"
        is_home_region = true
      }]
    }
  }
  mock_data "oci_identity_fault_domains" {
    defaults = {
      fault_domains = [{ name = "FAULT-DOMAIN-1" }]
    }
  }
  mock_data "oci_core_images" {
    defaults = {
      images = [{ id = "ocid1.image.oc1.ap-hyderabad-1.ubuntu" }]
    }
  }
  mock_data "oci_limits_resource_availability" {
    defaults = {
      available = 100
    }
  }
  mock_data "oci_core_boot_volumes" {
    defaults = {
      boot_volumes = []
    }
  }
  mock_data "oci_core_volume" {
    defaults = {
      id                  = "ocid1.volume.oc1.ap-hyderabad-1.data"
      availability_domain = "AD-1"
      compartment_id      = "ocid1.compartment.oc1..data"
      state               = "AVAILABLE"
      display_name        = "app-prod-data"
      size_in_gbs         = 100
    }
  }
  mock_data "oci_core_subnet" {
    defaults = {
      id                         = "ocid1.subnet.oc1.ap-hyderabad-1.private"
      vcn_id                     = "ocid1.vcn.oc1.ap-hyderabad-1.vcn"
      prohibit_public_ip_on_vnic = true
    }
  }
  mock_resource "oci_core_instance" {
    defaults = {
      id         = "ocid1.instance.oc1.ap-hyderabad-1.app"
      private_ip = "10.20.2.10"
    }
  }
}

variables {
  tenancy_id  = "ocid1.tenancy.oc1..example"
  region      = "ap-hyderabad-1"
  project     = "app"
  environment = "prod"
  host = {
    ad             = "AD-1"
    fd             = "FAULT-DOMAIN-1"
    image_name     = "Canonical-Ubuntu-24.04-aarch64-2026.01.15-0"
    shape          = "VM.Standard.A1.Flex"
    ocpus          = 2
    memory_gb      = 12
    boot_gb        = 50
    ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTerraformUnitTestOnly ops@example"
  }
  placement = {
    production_id = "ocid1.compartment.oc1..production"
    data_id       = "ocid1.compartment.oc1..data"
    network = {
      vcn_id            = "ocid1.vcn.oc1.ap-hyderabad-1.vcn"
      public_subnet_id  = "ocid1.subnet.oc1.ap-hyderabad-1.public"
      private_subnet_id = "ocid1.subnet.oc1.ap-hyderabad-1.private"
      host_nsg_id       = "ocid1.networksecuritygroup.oc1.ap-hyderabad-1.host"
      lb_nsg_id         = "ocid1.networksecuritygroup.oc1.ap-hyderabad-1.lb"
    }
  }
  volume_id = "ocid1.volume.oc1.ap-hyderabad-1.data"
  backup = {
    bucket           = "app-prod-logical"
    namespace        = "example-ns"
    recipient        = "age1ql3z7hjy54pw3hyww5ayyfg7zqgvc7w3j2elw8zmrj2kg5sfn9aqmcac8p"
    max_dump_bytes   = 500000000
    max_bucket_bytes = 2000000000
  }
  alert_email = "ops@example.com"
}

run "application_stack_with_health_alarms" {
  command = plan

  override_data {
    target = data.oci_core_subnet.selected["edge"]
    values = {
      id                         = "ocid1.subnet.oc1.ap-hyderabad-1.public"
      vcn_id                     = "ocid1.vcn.oc1.ap-hyderabad-1.vcn"
      prohibit_public_ip_on_vnic = false
    }
  }

  assert {
    condition     = oci_monitoring_alarm.down.pending_duration == "PT5M" && oci_monitoring_alarm.missing.pending_duration == "PT10M"
    error_message = "Health alarms must alert after 5m down and 10m missing telemetry."
  }

  assert {
    condition     = length(oci_events_rule.lifecycle) == 2
    error_message = "Expected stop and terminate lifecycle event rules."
  }
}

run "reject_over_200gb_combined_storage" {
  command = plan

  override_data {
    target = data.oci_core_subnet.selected["edge"]
    values = {
      id                         = "ocid1.subnet.oc1.ap-hyderabad-1.public"
      vcn_id                     = "ocid1.vcn.oc1.ap-hyderabad-1.vcn"
      prohibit_public_ip_on_vnic = false
    }
  }

  variables {
    host = {
      ad             = "AD-1"
      fd             = "FAULT-DOMAIN-1"
      image_name     = "Canonical-Ubuntu-24.04-aarch64-2026.01.15-0"
      shape          = "VM.Standard.A1.Flex"
      ocpus          = 2
      memory_gb      = 12
      boot_gb        = 150
      ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMockKeyForTerraformUnitTestOnly ops@example"
    }
  }

  expect_failures = [output.instance_id]
}
