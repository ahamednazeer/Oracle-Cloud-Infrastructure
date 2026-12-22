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

backend_file="$PWD/environments/oci/$ENV/backend-$STACK.hcl"

work_dir="${RUNNER_TEMP:?}/oci-work/$STACK"
artifact_dir="${RUNNER_TEMP:?}/plan-artifact"
plan_file="$work_dir/reviewed.tfplan"

redact() {
  sed -E 's/ocid1\.[A-Za-z0-9._-]+/[OCID]/g; s/[A-Za-z0-9_-]{48,}/[redacted]/g'
}

if [[ -f "$artifact_dir/plan.age" ]]; then
  [[ -n "${AGE_SECRET_KEY:-}" ]] || { echo "::error::Plan is encrypted (plan.age) but AGE_SECRET_KEY secret is missing"; exit 2; }
  key_file="$work_dir/age.key"
  printf '%s\n' "$AGE_SECRET_KEY" >"$key_file"
  chmod 600 "$key_file"
  age --decrypt -i "$key_file" -o "$plan_file" "$artifact_dir/plan.age"
  rm -f "$key_file"
elif [[ -f "$artifact_dir/plan.tfplan" ]]; then
  cp "$artifact_dir/plan.tfplan" "$plan_file"
else
  echo "::error::No plan.tfplan or plan.age found in downloaded artifact."
  exit 2
fi

expected_sha="$(awk '$2 == "plan.tfplan" { print $1 }' "$artifact_dir/SHA256SUMS")"
[[ "$expected_sha" =~ ^[0-9a-f]{64}$ ]] || { echo "::error::Missing plan.tfplan digest in SHA256SUMS"; exit 2; }
printf '%s  %s\n' "$expected_sha" "$plan_file" | sha256sum -c -

echo "==> Initializing $stack_dir ($ENV)"
if [[ "$STACK" == "bootstrap" ]]; then
  terraform -chdir="$stack_dir" init -input=false -lockfile=readonly >"$work_dir/init.log" 2>&1 || {
    echo "::error::terraform init failed:"
    tail -n 40 "$work_dir/init.log" | redact
    exit 1
  }
else
  [[ -f "$backend_file" ]] || { echo "::error::Missing $backend_file"; exit 2; }
  [[ -n "${OCI_STATE_BUCKET:-}" && -n "${OCI_NAMESPACE:-}" ]] || { echo "::error::Missing OCI_STATE_BUCKET or OCI_NAMESPACE variable"; exit 2; }
  terraform -chdir="$stack_dir" init -input=false -lockfile=readonly \
    -backend-config="$backend_file" \
    -backend-config="bucket=$OCI_STATE_BUCKET" \
    -backend-config="namespace=$OCI_NAMESPACE" >"$work_dir/init.log" 2>&1 || {
    echo "::error::terraform init failed:"
    tail -n 40 "$work_dir/init.log" | redact
    exit 1
  }
fi

echo "==> Re-evaluating OPA/Conftest policies before apply"
terraform -chdir="$stack_dir" show -json "$plan_file" >"$work_dir/plan.json"
conftest test -p policies "$work_dir/plan.json"
rm -f "$work_dir/plan.json"

echo "==> Applying verified plan to $stack_dir ($ENV)"
max_attempts=1
if [[ "$STACK" == "application" ]]; then
  max_attempts=12
fi

attempt=1
while true; do
  if terraform -chdir="$stack_dir" apply -input=false -no-color -lock-timeout=60s "$plan_file" >"$work_dir/apply.log" 2>&1; then
    break
  fi

  if [[ "$attempt" -lt "$max_attempts" ]] && grep -qi "Out of host capacity" "$work_dir/apply.log"; then
    echo "Attempt $attempt/$max_attempts hit OCI Out of host capacity. Waiting 90s before retry..."
    sleep 90
    attempt=$((attempt + 1))

    tfvars_file="$PWD/environments/oci/$ENV/$STACK.tfvars"
    var_args=(-var-file="$tfvars_file")
    if [[ -f "$work_dir/secrets.tfvars.json" ]]; then
      var_args+=(-var-file="$work_dir/secrets.tfvars.json")
    fi

    echo "==> Refreshing plan and re-checking OPA/Conftest policies (attempt $attempt/$max_attempts)"
    terraform -chdir="$stack_dir" plan -input=false -no-color -lock-timeout=60s "${var_args[@]}" -out="$plan_file" >"$work_dir/retry-plan.log" 2>&1 || {
      echo "::error::terraform plan failed on retry $attempt:"
      tail -n 40 "$work_dir/retry-plan.log" | redact
      exit 1
    }
    terraform -chdir="$stack_dir" show -json "$plan_file" >"$work_dir/plan.json"
    conftest test -p policies "$work_dir/plan.json"
    rm -f "$work_dir/plan.json"
    continue
  fi

  echo "::error::terraform apply failed (attempt $attempt/$max_attempts):"
  tail -n 60 "$work_dir/apply.log" | redact
  exit 1
done

apply_summary="$(grep -E '(Creation complete|Modifications complete|Destruction complete|Apply complete!)' "$work_dir/apply.log" | redact || true)"
if [[ -n "$apply_summary" ]]; then
  echo "$apply_summary"
fi

{
  echo "### OCI Terraform Apply Complete (\`${ENV}/${STACK}\`)"
  echo "- Verified plan SHA-256: \`${expected_sha}\`"
  echo "- OPA/Conftest pre-apply check: **PASSED**"
  if [[ -n "$apply_summary" ]]; then
    echo ""
    echo "#### Applied Changes"
    echo '```'
    echo "$apply_summary"
    echo '```'
  fi
} >> "${GITHUB_STEP_SUMMARY:-/dev/stdout}"
