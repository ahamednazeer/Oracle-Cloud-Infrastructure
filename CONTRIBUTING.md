# Contributing

## Workflow

1. Create a feature branch from `main`.
2. Make changes in `modules/oci/`, `stacks/oci/`, `bootstrap/oci/`, or `policies/`.
3. Run local checks before opening a pull request:
   ```bash
   bash scripts/check-local.sh
   ```
4. Open a pull request against `main`. CI runs formatting, validation, TFLint, Gitleaks, Checkov, Terraform Test, and OPA/Conftest policy tests automatically.
5. After merge to `main`, run the **OCI Plan** workflow for the target environment and stack, review the plan summary and policy results, then dispatch **OCI Apply** with required environment reviewer approval.

## Standards

- Keep all files LF-terminated (`.editorconfig`).
- Document every Terraform `variable` and `output` with a clear `description`.
- Never commit `*.tfvars`, `*.tfstate`, `*.tfplan`, private keys, or OCI credentials.
- Stay strictly within **OCI Always Free** guardrails enforced in `policies/`.
