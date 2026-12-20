# Pipeline Templates

Reusable CI/CD tooling is implemented as a GitHub Actions composite action in:

- `.github/actions/setup-iac-tools/action.yml` (pinned Terraform `1.17.3`, TFLint `v0.55.1`, Conftest `v0.58.0`, and optional `age`)

Workflows in `.github/workflows/` call this composite action and `ci.yml` via `workflow_call` so tool versions and quality gates remain consistent across CI, Plan, and Apply.
