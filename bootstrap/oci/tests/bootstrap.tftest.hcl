mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = {
      region_subscriptions = [{
        region_name    = "ap-hyderabad-1"
        is_home_region = true
      }]
    }
  }
  mock_data "oci_objectstorage_namespace" {
    defaults = {
      namespace = "example-ns"
    }
  }
}

variables {
  tenancy_id           = "ocid1.tenancy.oc1..example"
  region               = "ap-hyderabad-1"
  project              = "app"
  environment          = "prod"
  state_compartment_id = "ocid1.compartment.oc1..admin"
  bucket_name          = "app-prod-tfstate"
  state_groups = {
    platform    = { planner = "ocid1.group.oc1..p1", writer = "ocid1.group.oc1..w1" }
    data        = { planner = "ocid1.group.oc1..p2", writer = "ocid1.group.oc1..w2" }
    application = { planner = "ocid1.group.oc1..p3", writer = "ocid1.group.oc1..w3" }
  }
}

run "private_versioned_state_bucket" {
  command = plan

  assert {
    condition     = oci_objectstorage_bucket.state.access_type == "NoPublicAccess" && oci_objectstorage_bucket.state.versioning == "Enabled"
    error_message = "State bucket must be private and versioned."
  }

  assert {
    condition     = length(oci_identity_policy.state) == 3
    error_message = "Expected scoped state policies for platform, data, and application."
  }
}

run "reject_non_home_region" {
  command = plan

  variables {
    region = "us-ashburn-1"
  }

  expect_failures = [data.oci_identity_region_subscriptions.account]
}
