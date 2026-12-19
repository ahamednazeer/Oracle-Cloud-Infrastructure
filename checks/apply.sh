#!/usr/bin/env bash
set -euo pipefail
umask 077
case "$ROOT" in foundation|data|workload) ;; *) exit 2 ;; esac
[[ "$GITHUB_ACTIONS" == true && "$GITHUB_EVENT_NAME" == workflow_dispatch ]]
[[ "$APPROVED_PLAN_SHA256" =~ ^[0-9a-f]{64}$ ]]
[[ "$(git rev-parse HEAD)" == "$GITHUB_SHA" ]]
if env | grep -qE '^(TF_CLI_ARGS|TF_VAR_|TF_LOG|TF_WORKSPACE|TF_DATA_DIR|TF_REATTACH_PROVIDERS)'; then exit 2; fi
export TF_IN_AUTOMATION=1 CHECKPOINT_DISABLE=1 TF_DATA_DIR="$RUNNER_TEMP/apply-data"
mkdir "$TF_DATA_DIR"
review="/run/oci-review/$ROOT"
plan="$TF_DATA_DIR/reviewed.tfplan"
node policies/plan.mjs "$ROOT" "$review"
age --decrypt -i /run/oci-review/age.key -o "$plan" "$RUNNER_TEMP/review/plan.age"
printf '%s  %s\n' "$APPROVED_PLAN_SHA256" "$plan" | sha256sum -c -
tf() { terraform -chdir="terraform/$ROOT" "$@"; }
tf init -input=false -lockfile=readonly -backend-config="$review/backend.hcl" >"$TF_DATA_DIR/init.log" 2>&1
tf show -json "$plan" 2>"$TF_DATA_DIR/show.log" | node policies/plan.mjs "$ROOT" "$review" --evaluate
tf apply -input=false -lock-timeout=60s "$plan" >"$TF_DATA_DIR/apply.log" 2>&1
tf state list >"$TF_DATA_DIR/addresses"
test -s "$TF_DATA_DIR/addresses"
