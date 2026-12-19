#!/usr/bin/env bash
set -euo pipefail
export TF_IN_AUTOMATION=1 CHECKPOINT_DISABLE=1
node --test policies/plan.test.mjs checks/oci-session.test.mjs
python3 -B terraform/modules/host/backup/test_logical.py
terraform fmt -check -recursive terraform
for root in bootstrap foundation data workload; do
  (
    cd "terraform/$root"
    test -s .terraform.lock.hcl
    terraform init -input=false -backend=false -lockfile=readonly
    terraform validate
    if compgen -G 'tests/*.tftest.hcl' >/dev/null; then
      terraform test
    fi
  )
done
