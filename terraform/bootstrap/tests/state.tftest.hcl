mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = { region_subscriptions = [{ region_name = "test", is_home_region = true }] }
  }
  mock_data "oci_objectstorage_namespace" {
    defaults = { namespace = "example" }
  }
}
variables {
  region        = "test"
  tenancy_id    = "ocid1.tenancy.fixture"
  profile       = "mock"
  project       = "sample"
  environment   = "test"
  cost_verified = true

  state_compartment_id = "ocid1.compartment.fixture"
  bucket_name          = "fixture-storage"
  state_groups         = { for k in ["foundation", "workload", "data"] : k => { planner = "ocid1.group.plan.${k}", writer = "ocid1.group.writer.${k}" } }
}
run "private_versioned" {
  command = plan
  assert {
    condition     = oci_objectstorage_bucket.state.access_type == "NoPublicAccess" && oci_objectstorage_bucket.state.versioning == "Enabled" && length(oci_identity_policy.state) == 3 && length(distinct(values(local.keys))) == 3
    error_message = "State must be private, versioned and isolated."
  }
}
run "shared_identity" {
  command = plan
  variables { state_groups = { for k in ["foundation", "workload", "data"] : k => { planner = "ocid1.group.same", writer = "ocid1.group.same" } } }
  expect_failures = [var.state_groups]
}
run "wrong_region" {
  command = plan
  variables { region = "elsewhere" }
  expect_failures = [data.oci_identity_region_subscriptions.account]
}
run "unverified_cost" {
  command = plan
  variables { cost_verified = false }
  expect_failures = [var.cost_verified]
}
run "preserve_current_state" {
  command = plan
  assert {
    condition     = alltrue([for r in oci_objectstorage_object_lifecycle_policy.state.rules : r.target != "objects" && r.is_enabled])
    error_message = "Never expire live locks or current state."
  }
}
