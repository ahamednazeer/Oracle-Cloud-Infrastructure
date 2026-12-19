mock_provider "oci" {
  mock_data "oci_identity_region_subscriptions" {
    defaults = { region_subscriptions = [{ region_name = "test", is_home_region = true }] }
  }
  mock_data "oci_core_services" {
    defaults = { services = [{ id = "mock", cidr_block = "fixture" }] }
  }
}
variables {
  budget_amount    = 1
  region           = "test"
  tenancy_id       = "ocid1.tenancy.fixture"
  profile          = "mock"
  project          = "sample"
  environment      = "test"
  cost_verified    = true
  alert_email      = "ops@example.invalid"
  billing_currency = "USD"

  groups  = { for k in ["discovery", "planner", "workload", "storage", "backup", "recovery", "operator"] : k => "ocid1.group.${k}" }
  network = { vcn_cidr = "10.0.0.0/16", public_cidr = "10.0.1.0/24", private_cidr = "10.0.2.0/24", admin_cidr = "192.0.2.1/32" }
}
run "roles" {
  command = plan
  assert {
    condition     = length(oci_identity_policy.roles) == 7 && length(oci_identity_compartment.scope) == 3
    error_message = "Missing role or scope."
  }
}
run "public_admin" {
  command = plan
  variables { network = { vcn_cidr = "10.0.0.0/16", public_cidr = "10.0.1.0/24", private_cidr = "10.0.2.0/24", admin_cidr = "0.0.0.0/0" } }
  expect_failures = [var.network]
}
run "overlap" {
  command = plan
  variables { network = { vcn_cidr = "10.0.0.0/16", public_cidr = "10.0.1.0/24", private_cidr = "10.0.1.0/24", admin_cidr = "192.0.2.1/32" } }
  expect_failures = [var.network]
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
run "reject_unconverted_inr" {
  command = plan
  variables { billing_currency = "INR" }
  expect_failures = [var.budget_amount]
}
run "explicit_inr" {
  command = plan
  variables {
    billing_currency = "INR"
    budget_amount    = 100
  }
  assert {
    condition     = tonumber(oci_budget_budget.monthly.amount) == 100 && tonumber(oci_budget_alert_rule.actual.threshold) == 100
    error_message = "Native amounts must match."
  }
}
