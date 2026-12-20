mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = {
      region_subscriptions = [{
        region_name    = "ap-hyderabad-1"
        is_home_region = true
      }]
    }
  }
  mock_data "oci_core_services" {
    defaults = {
      services = [{
        id         = "ocid1.service.oc1.ap-hyderabad-1.all"
        cidr_block = "all-hyd-services-in-oracle-services-network"
        name       = "All HYD Services In Oracle Services Network"
      }]
    }
  }
  mock_resource "oci_bastion_bastion" {
    defaults = {
      id                          = "ocid1.bastion.oc1.ap-hyderabad-1.admin"
      private_endpoint_ip_address = "10.20.2.15"
    }
  }
}

variables {
  tenancy_id  = "ocid1.tenancy.oc1..example"
  region      = "ap-hyderabad-1"
  project     = "app"
  environment = "prod"
  network = {
    dns_label    = "appprod"
    vcn_cidr     = "10.20.0.0/16"
    public_cidr  = "10.20.1.0/24"
    private_cidr = "10.20.2.0/24"
    admin_cidr   = "198.51.100.10/32"
  }
  groups = {
    discovery = "ocid1.group.oc1..discovery"
    planner   = "ocid1.group.oc1..planner"
    workload  = "ocid1.group.oc1..workload"
    storage   = "ocid1.group.oc1..storage"
    backup    = "ocid1.group.oc1..backup"
    recovery  = "ocid1.group.oc1..recovery"
    operator  = "ocid1.group.oc1..operator"
  }
  billing_currency = "USD"
  budget_amount    = 1
  alert_email      = "ops@example.com"
}

run "platform_compartments_and_network" {
  command = plan

  assert {
    condition     = length(oci_identity_compartment.scope) == 3
    error_message = "Expected platform, production, and data child compartments."
  }
}

run "reject_non_home_region" {
  command = plan

  variables {
    region = "us-phoenix-1"
  }

  expect_failures = [data.oci_identity_region_subscriptions.account]
}
