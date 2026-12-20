#!/usr/bin/env bash
set -euo pipefail

export TF_IN_AUTOMATION=1
export CHECKPOINT_DISABLE=1
export TF_PLUGIN_CACHE_DIR="${RUNNER_TEMP:-/tmp}/tf-plugin-cache"
mkdir -p "$TF_PLUGIN_CACHE_DIR"

echo "==> Running Node OIDC script tests"
node --test pipelines/scripts/oci-session.test.mjs

echo "==> Running Python backup script tests"
python3 -B modules/oci/compute/backup/test_logical.py

echo "==> Checking Terraform formatting"
terraform fmt -check -recursive bootstrap modules stacks

TF_DIRS=(
  bootstrap/oci
  modules/oci/networking
  modules/oci/security
  modules/oci/compute
  modules/oci/load-balancer
  modules/oci/database
  stacks/oci/platform
  stacks/oci/data
  stacks/oci/application
)

for dir in "${TF_DIRS[@]}"; do
  echo "==> Validating and testing $dir"
  (
    cd "$dir"
    if [[ -f .terraform.lock.hcl ]]; then
      terraform init -input=false -backend=false -lockfile=readonly >/dev/null
    else
      terraform init -input=false -backend=false >/dev/null
    fi
    terraform validate
    if compgen -G 'tests/*.tftest.hcl' >/dev/null; then
      terraform test
    fi
  )
done

echo "==> All offline validation and Terraform tests passed."
