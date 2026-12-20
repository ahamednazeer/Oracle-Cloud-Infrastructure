mock_provider "oci" {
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
  tenancy_id     = "ocid1.tenancy.oc1..example"
  compartment_id = "ocid1.compartment.oc1..data"
  region         = "ap-hyderabad-1"
  name           = "app-prod"
  project        = "app"
  tags           = { Project = "app", Environment = "prod" }
  ad             = "AD-1"
  data_gb        = 100
  backup_days    = 3
  logical_backup = {
    daily_bytes          = 500000000
    state_bytes          = 50000000
    other_bytes          = 0
    headroom_bytes       = 500000000
    standard_limit_bytes = 10000000000
  }
}

run "private_volume_and_logical_bucket" {
  command = plan

  assert {
    condition     = tonumber(oci_core_volume.data.vpus_per_gb) == 10
    error_message = "Always Free block volume must use 10 VPUs/GB."
  }

  assert {
    condition     = oci_objectstorage_bucket.logical.access_type == "NoPublicAccess"
    error_message = "Logical backup bucket must be private."
  }

  assert {
    condition     = length(oci_identity_dynamic_group.writer) == 0
    error_message = "Writer dynamic group must not be created until backup_instance_id is supplied."
  }
}

run "bind_single_writer_instance" {
  command = plan

  variables {
    backup_instance_id = "ocid1.instance.oc1.ap-hyderabad-1.exampleinstance123"
  }

  assert {
    condition     = length(oci_identity_dynamic_group.writer) == 1
    error_message = "Expected single-instance writer dynamic group."
  }
}

run "reject_over_10gb_standard_limit" {
  command = plan

  variables {
    logical_backup = {
      daily_bytes          = 3000000000
      state_bytes          = 50000000
      other_bytes          = 0
      headroom_bytes       = 500000000
      standard_limit_bytes = 10000000000
    }
  }

  expect_failures = [var.logical_backup]
}
