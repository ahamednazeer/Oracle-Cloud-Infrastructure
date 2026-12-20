mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = {
      region_subscriptions = [{
        region_name    = "ap-hyderabad-1"
        is_home_region = true
      }]
    }
  }
  mock_data "oci_limits_resource_availability" {
    defaults = {
      available = 150
    }
  }
  mock_data "oci_core_volumes" {
    defaults = {
      volumes = []
    }
  }
  mock_data "oci_objectstorage_namespace" {
    defaults = {
      namespace = "example-ns"
    }
  }
}

variables {
  tenancy_id  = "ocid1.tenancy.oc1..example"
  region      = "ap-hyderabad-1"
  project     = "app"
  environment = "prod"
  data_id     = "ocid1.compartment.oc1..data"
  ad          = "AD-1"
  data_gb     = 100
  logical_backup = {
    daily_bytes          = 500000000
    state_bytes          = 50000000
    other_bytes          = 0
    headroom_bytes       = 500000000
    standard_limit_bytes = 10000000000
  }
}

run "data_stack_plan" {
  command = plan

  assert {
    condition     = output.max_bucket_bytes == 2000000000
    error_message = "max_bucket_bytes should equal 4 * daily_bytes."
  }
}
