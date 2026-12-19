#!/usr/bin/env bash
set -euo pipefail
umask 077
unset ACTIONS_ID_TOKEN_REQUEST_TOKEN ACTIONS_ID_TOKEN_REQUEST_URL
dir="${RUNNER_TEMP:?}/oci-review/bootstrap"
mkdir -p "$HOME/.oci"
install -m 600 "$dir/key.pem" "$HOME/.oci/key.pem"
install -m 600 "$dir/token" "$HOME/.oci/token"
profile="$(jq -er '.profile | strings | select(test("^[A-Za-z0-9_-]+$"))' "$dir/terraform.tfvars.json")"
{
  printf '[%s]\n' "$profile"
  printf 'tenancy=%s\n' "$(jq -er .tenancy_id "$dir/terraform.tfvars.json")"
  printf 'region=%s\n' "$(jq -er .region "$dir/terraform.tfvars.json")"
  printf 'key_file=%s\n' "$HOME/.oci/key.pem"
  printf 'fingerprint=%s\n' "$(openssl rsa -pubout -outform DER -in "$HOME/.oci/key.pem" 2>/dev/null | openssl md5 -c | awk '{print $2}')"
  printf 'security_token_file=%s\n' "$HOME/.oci/token"
} > "$HOME/.oci/config"
chmod 600 "$HOME/.oci/config"
export TF_IN_AUTOMATION=1 CHECKPOINT_DISABLE=1
tf() {
  terraform -chdir=terraform/bootstrap "$@" >"$RUNNER_TEMP/bootstrap-$1.log" 2>&1 || {
    echo "Terraform $1 failed. Inspect restricted runner logs." >&2
    return 1
  }
}
tf init -backend=false -input=false -lockfile=readonly
tf validate
plan="$RUNNER_TEMP/bootstrap.tfplan"
terraform -chdir=terraform/bootstrap plan -input=false -no-color -var-file="$dir/terraform.tfvars.json" -out="$plan" >"$RUNNER_TEMP/bootstrap-plan.log" 2>&1 || {
  echo 'Live bootstrap plan failed. Inspect restricted runner logs.' >&2
  exit 1
}
terraform -chdir=terraform/bootstrap show -json "$plan" >"$RUNNER_TEMP/bootstrap-plan.json" 2>"$RUNNER_TEMP/bootstrap-show.log"
node checks/bootstrap-policy.mjs "$RUNNER_TEMP/bootstrap-plan.json" "$dir/terraform.tfvars.json"
age -r "$PLAN_RECIPIENT" -o "$RUNNER_TEMP/bootstrap-plan.age" "$plan"
sha256sum "$RUNNER_TEMP/bootstrap-plan.age" >"$RUNNER_TEMP/bootstrap-SHA256SUMS"
echo 'Bootstrap dry run passed policy checks. The encrypted plan is available for one day. No resources were created.' >> "$GITHUB_STEP_SUMMARY"
