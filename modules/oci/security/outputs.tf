output "budget_id" {
  description = "OCID of the monthly tenancy budget."
  value       = oci_budget_budget.monthly.id
}

output "policy_ids" {
  description = "Map of role name to OCI IAM policy OCID."
  value       = { for k, v in oci_identity_policy.roles : k => v.id }
}
