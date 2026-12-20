# Generic non-secret config for prod bootstrap.
# Supply tenancy_id via GitHub Secret OCI_TENANCY_ID, and state_compartment_id, bucket_name,
# state_groups via GitHub Environment secret SECRET_VARS_JSON.

region      = "ap-hyderabad-1"
project     = "ai-trader"
environment = "prod"
