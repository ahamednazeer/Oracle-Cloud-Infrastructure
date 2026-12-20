mock_provider "oci" {}

variables {
  tenancy_id = "ocid1.tenancy.oc1..example"
  name       = "app-prod"
  tags       = { Project = "app", Environment = "prod" }
  compartments = {
    project    = "ocid1.compartment.oc1..project"
    platform   = "ocid1.compartment.oc1..platform"
    production = "ocid1.compartment.oc1..production"
    data       = "ocid1.compartment.oc1..data"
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
  bastion_id       = "ocid1.bastion.oc1.ap-hyderabad-1.admin"
  private_cidr     = "10.20.2.0/24"
  billing_currency = "USD"
  budget_amount    = 1
  alert_email      = "ops@example.com"
}

run "valid_usd_budget_and_policies" {
  command = plan

  assert {
    condition     = length(oci_identity_policy.roles) == 7
    error_message = "Expected seven least-privilege role policies."
  }

  assert {
    condition     = oci_budget_budget.monthly.amount == 1
    error_message = "Expected 1 USD monthly budget."
  }
}

run "reject_mismatched_inr_amount" {
  command = plan

  variables {
    billing_currency = "INR"
    budget_amount    = 1
  }

  expect_failures = [var.budget_amount]
}

run "reject_shared_group_ocids" {
  command = plan

  variables {
    groups = {
      discovery = "ocid1.group.oc1..same"
      planner   = "ocid1.group.oc1..same"
      workload  = "ocid1.group.oc1..workload"
      storage   = "ocid1.group.oc1..storage"
      backup    = "ocid1.group.oc1..backup"
      recovery  = "ocid1.group.oc1..recovery"
      operator  = "ocid1.group.oc1..operator"
    }
  }

  expect_failures = [var.groups]
}
