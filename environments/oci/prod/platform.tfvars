# Generic non-secret config for prod platform stack.
# Supply tenancy_id via GitHub Secret OCI_TENANCY_ID, and groups, network, alert_email
# via GitHub Environment secret SECRET_VARS_JSON.

region           = "ap-hyderabad-1"
project          = "ai-trader"
environment      = "prod"
billing_currency = "INR"
budget_amount    = 100
