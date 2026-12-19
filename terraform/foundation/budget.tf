variable "billing_currency" {
  type     = string
  nullable = false
  validation {
    condition     = contains(["USD", "INR"], var.billing_currency)
    error_message = "Confirm the actual rate-card currency first."
  }
}
variable "budget_amount" {
  description = "Approved whole rate-card units. No automatic exchange rate conversion."
  type        = number
  nullable    = false
  validation {
    condition     = var.billing_currency == "USD" ? var.budget_amount == 1 : var.budget_amount == 100
    error_message = "Use one USD or 100 INR."
  }
}
variable "alert_email" {
  type     = string
  nullable = false
  validation {
    condition     = can(regex("^[^@, ]+@[^@, ]+\\.[^@, ]+$", var.alert_email))
    error_message = "Supply one approved budget recipient."
  }
}
resource "oci_budget_budget" "monthly" {
  compartment_id = var.tenancy_id
  target_type    = "COMPARTMENT"
  targets        = [var.tenancy_id]
  display_name   = "${local.name}-monthly"
  amount         = var.budget_amount
  reset_period   = "MONTHLY"
  freeform_tags  = local.tags
}
resource "oci_budget_alert_rule" "actual" {
  budget_id      = oci_budget_budget.monthly.id
  display_name   = "${local.name}-actual"
  type           = "ACTUAL"
  threshold      = var.budget_amount
  threshold_type = "ABSOLUTE"
  recipients     = var.alert_email
}
