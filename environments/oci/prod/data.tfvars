# Generic non-secret config for prod data stack.
# Supply tenancy_id via GitHub Secret OCI_TENANCY_ID, and ad, data_id, existing_volume_id,
# backup_instance_id via GitHub Environment secret SECRET_VARS_JSON.

region      = "ap-hyderabad-1"
project     = "ai-trader"
environment = "prod"
data_gb     = 100
backup_days = 3

logical_backup = {
  daily_bytes          = 500000000
  state_bytes          = 50000000
  other_bytes          = 0
  headroom_bytes       = 500000000
  standard_limit_bytes = 10000000000
}
