# Compliance Tests

OPA/Conftest Rego policies live in `policies/` and are verified with:

```bash
conftest verify -p policies
```

During CI `plan` and `apply`, `conftest test -p policies plan.json` evaluates the rendered Terraform plan JSON against both Always Free cost guardrails (`policies/always_free.rego`) and security invariants (`policies/security.rego`).
