mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = { region_subscriptions = [{ region_name = "test", is_home_region = true }] }
  }
  mock_data "oci_core_boot_volumes" { defaults = { boot_volumes = [] } }
  mock_data "oci_core_volume" { defaults = { id = "vol", display_name = "sample-test-data", availability_domain = "test-ad", compartment_id = "data", state = "AVAILABLE", size_in_gbs = 100 } }
  mock_data "oci_identity_fault_domains" {
    defaults = { fault_domains = [{ name = "test-fd" }] }
  }
  mock_data "oci_core_images" {
    defaults = { images = [{ id = "fixture" }] }
  }
  mock_data "oci_limits_resource_availability" {
    defaults = { available = 200 }
  }

}
override_data {
  target = data.oci_core_subnet.selected["host"]
  values = { id = "private", vcn_id = "vcn", prohibit_public_ip_on_vnic = true }
}
override_data {
  target = data.oci_core_subnet.selected["edge"]
  values = { id = "public", vcn_id = "vcn", prohibit_public_ip_on_vnic = false }
}
variables {
  backup        = { bucket = "sample-test-logical", namespace = "fixture", recipient = "age1${join("", [for i in range(58) : "a"])}", max_dump_bytes = 1000000, max_bucket_bytes = 4000000 }
  region        = "test"
  tenancy_id    = "ocid1.tenancy.fixture"
  profile       = "mock"
  project       = "sample"
  environment   = "test"
  cost_verified = true
  alert_email   = "ops@example.invalid"

  volume_id = "vol"
  placement = { production_id = "app", data_id = "data", network = { public_subnet_id = "pub", private_subnet_id = "priv", host_nsg_id = "host", lb_nsg_id = "lb", vcn_id = "vcn" } }
  host      = { ad = "test-ad", fd = "test-fd", image_name = "Canonical-Ubuntu-24.04-aarch64-2000.01.01-0", shape = "VM.Standard.A1.Flex", ocpus = 2, memory_gb = 12, boot_gb = 50, ssh_public_key = "ssh-ed25519 Zml4dHVyZQ==" }
  review    = { pricing_verified = true, storage_measured = true, image_eligible = true, other_ocpu_hours = 0, other_gb_hours = 0 }
}
run "eligible" {
  command = plan
}

run "paid_shape" {
  command = plan
  variables { host = { ad = "test-ad", fd = "test-fd", image_name = "Canonical-Ubuntu-24.04-aarch64-2000.01.01-0", shape = "VM.Standard.A2.Flex", ocpus = 2, memory_gb = 12, boot_gb = 50, ssh_public_key = "ssh-ed25519 Zml4dHVyZQ==" } }
  expect_failures = [var.host]
}
run "too_large" {
  command = plan
  variables { host = { ad = "test-ad", fd = "test-fd", image_name = "Canonical-Ubuntu-24.04-aarch64-2000.01.01-0", shape = "VM.Standard.A1.Flex", ocpus = 2, memory_gb = 12, boot_gb = 151, ssh_public_key = "ssh-ed25519 Zml4dHVyZQ==" } }
  expect_failures = [var.host]
}
run "prior_usage" {
  command = plan
  variables { review = { pricing_verified = true, storage_measured = true, image_eligible = true, other_ocpu_hours = 13, other_gb_hours = 0 } }
  expect_failures = [var.review]
}
run "unverified_cost" {
  command = plan
  variables { review = { pricing_verified = false, storage_measured = true, image_eligible = true, other_ocpu_hours = 0, other_gb_hours = 0 } }
  expect_failures = [var.review]
}
run "health_alarm" {
  command = plan
  override_module {
    target          = module.host
    override_during = plan
    outputs         = { instance_id = "fixture-instance", private_ip = "10.0.2.4" }
  }
  assert {
    condition     = endswith(oci_monitoring_alarm.missing.query, ".absent()") && oci_monitoring_alarm.missing.pending_duration == "PT10M" && length(oci_events_rule.lifecycle) == 2 && alltrue([for rule in oci_events_rule.lifecycle : one(jsondecode(rule.condition).data.resourceId) == "fixture-instance" && one(one(rule.actions).actions).action_type == "ONS"]) && contains(jsondecode(oci_events_rule.lifecycle["stop"].condition).data.additionalDetails.instanceActionType, "stop") && contains(jsondecode(oci_events_rule.lifecycle["terminate"].condition).eventType, "com.oraclecloud.computeapi.terminateinstance.end")
    error_message = "Require instance-scoped lifecycle events and absent telemetry notifications."
  }
  assert {
    condition     = oci_monitoring_alarm.down.is_enabled && oci_monitoring_alarm.down.pending_duration == "PT5M" && oci_ons_subscription.health.protocol == "EMAIL"
    error_message = "Missing instance health alert."
  }
}
