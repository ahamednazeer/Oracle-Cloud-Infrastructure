# Generic non-secret config for dev platform stack.
# Supply tenancy_id via GitHub Secret OCI_TENANCY_ID, and groups, network, alert_email
# via GitHub Environment secret SECRET_VARS_JSON.

region           = "ap-hyderabad-1"
project          = "ai-trader"
environment      = "dev"
billing_currency = "INR"
budget_amount    = 100
