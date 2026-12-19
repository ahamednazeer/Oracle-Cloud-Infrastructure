#!/usr/bin/env bash
# Only on a disposable, protected runner. Never emit provider output to CI logs.
set -euo pipefail
umask 077
case "$ROOT" in foundation|data|workload) ;; *) exit 2 ;; esac
[[ "$PLAN_RECIPIENT" =~ ^age1[a-z0-9]{58}$ ]]
export TF_IN_AUTOMATION=1 CHECKPOINT_DISABLE=1
if env | grep -qE '^(TF_CLI_ARGS|TF_VAR_|TF_LOG|TF_WORKSPACE|TF_DATA_DIR|TF_REATTACH_PROVIDERS)'; then
  echo 'Remove Terraform overrides from the runner.' >&2
  exit 2
fi
review="$RUNNER_TEMP/oci-review/$ROOT"
unset ACTIONS_ID_TOKEN_REQUEST_TOKEN ACTIONS_ID_TOKEN_REQUEST_URL
export OCI_RESOURCE_PRINCIPAL_VERSION=2.2
export OCI_RESOURCE_PRINCIPAL_PRIVATE_PEM="$review/key.pem"
export OCI_RESOURCE_PRINCIPAL_RPST="$review/token"
export OCI_RESOURCE_PRINCIPAL_REGION="$(jq -er .region "$review/terraform.tfvars.json")"
mkdir "$RUNNER_TEMP/review"
node policies/plan.mjs "$ROOT" "$review"
export TF_DATA_DIR="$RUNNER_TEMP/tf-data"
mkdir "$TF_DATA_DIR"
policy="$PWD/policies/plan.mjs"
cd "terraform/$ROOT"
if compgen -G '*.tfvars*' | grep -Eq '(terraform|\.auto)\.tfvars(\.json)?$'; then exit 2; fi
tf() {
  terraform "$@" >"$RUNNER_TEMP/terraform.log" 2>&1 || {
    echo "Terraform $1 failed. Inspect restricted runner logs before disposal." >&2
    return 1
  }
}
printf '%s\n' 'provider "oci" {' '  auth = "ResourcePrincipal"' '  config_file_profile = null' '}' > hosted_override.tf
tf init -input=false -lockfile=readonly -backend-config="$review/backend.hcl" -backend-config=auth=ResourcePrincipal
tf validate
cd "$RUNNER_TEMP/review"
workdir="$GITHUB_WORKSPACE/terraform/$ROOT"
terraform -chdir="$workdir" plan -input=false -lock-timeout=60s -var-file="$review/terraform.tfvars.json" -out="$PWD/plan.tfplan" >"$RUNNER_TEMP/plan.log" 2>&1
terraform -chdir="$workdir" show -json "$PWD/plan.tfplan" 2>"$RUNNER_TEMP/show.log" | node "$policy" "$ROOT" "$review" --evaluate
age -r "$PLAN_RECIPIENT" -o plan.age plan.tfplan
sha256sum plan.tfplan plan.age > SHA256SUMS
cat SHA256SUMS
