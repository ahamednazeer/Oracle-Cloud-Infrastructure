# Generic non-secret config for prod application stack.
# Supply tenancy_id via GitHub Secret OCI_TENANCY_ID, and placement, volume_id, host, backup,
# alert_email via GitHub Environment secret SECRET_VARS_JSON.

region      = "ap-hyderabad-1"
project     = "ai-trader"
environment = "prod"
