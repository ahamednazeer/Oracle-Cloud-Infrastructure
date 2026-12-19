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
review="/run/oci-review/$ROOT"
mkdir "$RUNNER_TEMP/review"
node policies/plan.mjs "$ROOT" "$review"
bash checks/validate.sh
trivy config --exit-code 1 --severity HIGH,CRITICAL terraform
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
tf init -input=false -lockfile=readonly -backend-config="$review/backend.hcl"
tf validate
cd "$RUNNER_TEMP/review"
workdir="$GITHUB_WORKSPACE/terraform/$ROOT"
terraform -chdir="$workdir" plan -input=false -lock-timeout=60s -var-file="$review/terraform.tfvars.json" -out="$PWD/plan.tfplan" >"$RUNNER_TEMP/plan.log" 2>&1
terraform -chdir="$workdir" show -json "$PWD/plan.tfplan" 2>"$RUNNER_TEMP/show.log" | node "$policy" "$ROOT" "$review" --evaluate
age -r "$PLAN_RECIPIENT" -o plan.age plan.tfplan
sha256sum plan.tfplan plan.age > SHA256SUMS
cat SHA256SUMS
