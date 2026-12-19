#!/usr/bin/env bash
set -euo pipefail
umask 077
unset ACTIONS_ID_TOKEN_REQUEST_TOKEN ACTIONS_ID_TOKEN_REQUEST_URL
dir="${RUNNER_TEMP:?}/oci-review/compartments"
mkdir -p "$HOME/.oci"
install -m 600 "$dir/key.pem" "$HOME/.oci/key.pem"
install -m 600 "$dir/token" "$HOME/.oci/token"
{
  printf '[DEFAULT]\n'
  printf 'tenancy=%s\n' "$(jq -er .tenancy_id "$dir/terraform.tfvars.json")"
  printf 'region=%s\n' "$(jq -er .region "$dir/terraform.tfvars.json")"
  printf 'key_file=%s\n' "$HOME/.oci/key.pem"
  printf 'security_token_file=%s\n' "$HOME/.oci/token"
} > "$HOME/.oci/config"
chmod 600 "$HOME/.oci/config"
export TF_IN_AUTOMATION=1 CHECKPOINT_DISABLE=1
cp terraform/foundation/{compartments.tf,.terraform.lock.hcl} checks/preview.tf "$dir/"
cd "$dir"
terraform init -input=false -lockfile=readonly
terraform validate
terraform plan -input=false -no-color -out=preview >plan.log 2>&1 || {
  echo "::error::Live OCI plan failed. Check the resource principal, ListRegionSubscriptions grant and home region."
  exit 1
}
terraform show -json preview 2>show.log | jq -e '
  (.planned_values.root_module.resources | any(.address=="data.oci_identity_region_subscriptions.account" and (.values.region_subscriptions | length > 0))) and
  ([.resource_changes[] | select(.mode=="managed")] |
    length == 4 and all(.type=="oci_identity_compartment" and .change.actions==["create"]))
' >/dev/null
echo 'Live OCI home region verified. Empty-state preview proposes four compartments (project, platform, production, data). No updates or deletes. No remote state or network resources evaluated.' | tee -a "$GITHUB_STEP_SUMMARY"
