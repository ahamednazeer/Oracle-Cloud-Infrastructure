#!/usr/bin/env bash
set -euo pipefail

bash pipelines/scripts/validate.sh

if command -v tflint >/dev/null 2>&1; then
  echo "==> Running TFLint"
  tflint --init --config="$PWD/.tflint.hcl"
  tflint --recursive --config="$PWD/.tflint.hcl"
else
  echo "WARN: tflint not installed locally (enforced in CI)"
fi

if command -v conftest >/dev/null 2>&1; then
  echo "==> Running Conftest policy unit tests"
  conftest verify -p policies
else
  echo "WARN: conftest not installed locally (enforced in CI)"
fi

if command -v checkov >/dev/null 2>&1; then
  echo "==> Running Checkov"
  checkov --config-file .checkov.yaml -d .
else
  echo "WARN: checkov not installed locally (enforced in CI)"
fi

if command -v gitleaks >/dev/null 2>&1; then
  echo "==> Running Gitleaks"
  gitleaks detect --no-git --source .
else
  echo "WARN: gitleaks not installed locally (enforced in CI)"
fi
