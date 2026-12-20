#!/usr/bin/env bash
set -euo pipefail
umask 077

export TF_IN_AUTOMATION=1
export CHECKPOINT_DISABLE=1

case "${ENV:-}" in
  dev|prod) ;;
  *) echo "::error::Invalid ENV '${ENV:-}'. Expected dev or prod."; exit 2 ;;
esac

case "${STACK:-}" in
  bootstrap)   stack_dir="bootstrap/oci" ;;
  platform)    stack_dir="stacks/oci/platform" ;;
  data)        stack_dir="stacks/oci/data" ;;
  application) stack_dir="stacks/oci/application" ;;
  *)
    echo "::error::Invalid STACK '${STACK:-}'. Expected bootstrap, platform, data, or application."
    exit 2
    ;;
esac

env_dir="$PWD/environments/oci/$ENV"
tfvars_file="$env_dir/$STACK.tfvars"
backend_file="$env_dir/backend-$STACK.hcl"
work_dir="${RUNNER_TEMP:?}/oci-work/$STACK"
out_dir="${RUNNER_TEMP:?}/plan-output"
mkdir -p "$out_dir"

[[ -f "$tfvars_file" ]] || { echo "::error::Missing $tfvars_file"; exit 2; }

redact() {
  sed -E 's/ocid1\.[A-Za-z0-9._-]+/[OCID]/g; s/[A-Za-z0-9_-]{48,}/[redacted]/g'
}

echo "==> Initializing $stack_dir ($ENV)"
if [[ "$STACK" == "bootstrap" ]]; then
  terraform -chdir="$stack_dir" init -input=false -lockfile=readonly >"$out_dir/init.log" 2>&1 || {
    echo "::error::terraform init failed:"
    tail -n 40 "$out_dir/init.log" | redact
    exit 1
  }
else
  [[ -f "$backend_file" ]] || { echo "::error::Missing $backend_file"; exit 2; }
  [[ -n "${OCI_STATE_BUCKET:-}" && -n "${OCI_NAMESPACE:-}" ]] || { echo "::error::Missing OCI_STATE_BUCKET or OCI_NAMESPACE variable"; exit 2; }
  terraform -chdir="$stack_dir" init -input=false -lockfile=readonly \
    -backend-config="$backend_file" \
    -backend-config="bucket=$OCI_STATE_BUCKET" \
    -backend-config="namespace=$OCI_NAMESPACE" >"$out_dir/init.log" 2>&1 || {
    echo "::error::terraform init failed:"
    tail -n 40 "$out_dir/init.log" | redact
    exit 1
  }
fi

terraform -chdir="$stack_dir" validate

var_args=(-var-file="$tfvars_file")
if [[ -f "$work_dir/secrets.tfvars.json" ]]; then
  var_args+=(-var-file="$work_dir/secrets.tfvars.json")
fi

echo "==> Running terraform plan for $stack_dir ($ENV)"
if ! terraform -chdir="$stack_dir" plan \
  -input=false \
  -no-color \
  -lock-timeout=60s \
  "${var_args[@]}" \
  -out="$out_dir/plan.tfplan" >"$out_dir/plan.log" 2>&1; then
  echo "::error::terraform plan failed:"
  tail -n 60 "$out_dir/plan.log" | redact
  exit 1
fi

terraform -chdir="$stack_dir" show -json "$out_dir/plan.tfplan" >"$out_dir/plan.json"

echo "==> Evaluating OPA/Conftest policies against plan.json"
conftest test -p policies "$out_dir/plan.json"

has_changes="$(jq -r '
  [(.resource_changes // [])[] | select(.mode == "managed") | .change.actions | select(. != ["no-op"])] |
  if length > 0 then "true" else "false" end
' "$out_dir/plan.json")"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "has_changes=$has_changes" >> "$GITHUB_OUTPUT"
fi

summary="$(jq -r '
  [.resource_changes[]? | select(.mode == "managed") | .change.actions | join("+")] |
  group_by(.) | map({action: .[0], count: length}) |
  if length == 0 then "No managed resource changes."
  else map("- **\(.action)**: \(.count)") | join("\n")
  end
' "$out_dir/plan.json")"

if [[ -n "${PLAN_RECIPIENT:-}" ]]; then
  [[ "$PLAN_RECIPIENT" =~ ^age1[a-z0-9]{58}$ ]] || { echo "::error::Invalid PLAN_RECIPIENT age key"; exit 2; }
  age -r "$PLAN_RECIPIENT" -o "$out_dir/plan.age" "$out_dir/plan.tfplan"
  (cd "$out_dir" && sha256sum plan.tfplan plan.age > SHA256SUMS)
  rm -f "$out_dir/plan.tfplan"
else
  (cd "$out_dir" && sha256sum plan.tfplan > SHA256SUMS)
fi

rm -f "$out_dir/plan.json" "$out_dir/plan.log" "$out_dir/init.log"

{
  echo "### OCI Terraform Plan Summary (\`${ENV}/${STACK}\`)"
  echo ""
  echo "$summary"
  echo ""
  echo "#### Plan Checksum"
  echo '```'
  cat "$out_dir/SHA256SUMS"
  echo '```'
  echo ""
  echo "OPA/Conftest Always Free & Security policy checks: **PASSED**"
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
