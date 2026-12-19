mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = { region_subscriptions = [{ region_name = "test", is_home_region = true }] }
  }
  mock_data "oci_limits_resource_availability" {
    defaults = { available = 100 }
  }
  mock_data "oci_core_volumes" {
    defaults = { volumes = [] }
  }
}
variables {
  region        = "test"
  tenancy_id    = "ocid1.tenancy.fixture"
  profile       = "mock"
  project       = "sample"
  environment   = "test"
  cost_verified = true

  data_id          = "ocid1.compartment.fixture"
  ad               = "mock"
  storage_measured = true
  data_gb          = 100
  logical_backup   = { daily_bytes = 2000000000, state_bytes = 500000000, other_bytes = 500000000, headroom_bytes = 1000000000, standard_limit_bytes = 10000000000 }
}
run "retained" {
  command = plan
  assert {
    condition     = oci_core_volume.data.freeform_tags["CostProfile"] == "always-free" && oci_core_volume.data.freeform_tags["Component"] == "data"
    error_message = "Data classification required."
  }
}
run "lost_volume" {
  command = plan
  variables { existing_volume_id = "missing" }
  expect_failures = [oci_core_volume.data]
}
run "exceeds_free" {
  command = plan
  variables { data_gb = 101 }
  expect_failures = [oci_core_volume.data]
}
run "unmeasured" {
  command = plan
  variables { storage_measured = false }
  expect_failures = [var.storage_measured]
}
run "retention_cap" {
  command = plan
  variables { backup_days = 4 }
  expect_failures = [var.backup_days]
}
run "private_objects" {
  command = plan
  assert {
    condition     = oci_objectstorage_bucket.logical.access_type == "NoPublicAccess" && oci_objectstorage_bucket.logical.versioning == "Disabled" && tonumber(one(oci_objectstorage_object_lifecycle_policy.logical.rules).time_amount) == 3 && one(oci_objectstorage_object_lifecycle_policy.logical.rules).action == "DELETE" && length(oci_identity_dynamic_group.writer) == 0 && length(oci_identity_policy.writer) == 0 && output.max_bucket_bytes == 8000000000
    error_message = "Require private expiring objects without initial instance access."
  }
}
run "single_writer" {
  command = plan
  variables { backup_instance_id = "ocid1.instance.oc1.test.fixture" }
  assert {
    condition     = oci_identity_dynamic_group.writer[0].matching_rule == "ALL {instance.id = 'ocid1.instance.oc1.test.fixture'}" && length(oci_identity_policy.writer[0].statements) == 2 && anytrue([for s in oci_identity_policy.writer[0].statements : strcontains(s, "target.object.name='logical/*',request.permission='OBJECT_CREATE'")])
    error_message = "Require one workload principal with prefix-scoped create permission."
  }
}
run "one_byte_over" {
  command = plan
  variables {
    logical_backup = { daily_bytes = 2000000000, state_bytes = 500000001, other_bytes = 500000000, headroom_bytes = 1000000000, standard_limit_bytes = 10000000000 }
  }
  expect_failures = [var.logical_backup]
}
run "invalid_trial_limit" {
  command = plan
  variables {
    logical_backup = { daily_bytes = 2000000000, state_bytes = 500000000, other_bytes = 500000000, headroom_bytes = 1000000000, standard_limit_bytes = 20000000000 }
  }
  expect_failures = [var.logical_backup]
}
