# ADR 001: OCI Always Free Guardrails & GitHub OIDC Federation

## Status
Accepted

## Context
We need production-grade Infrastructure as Code on Oracle Cloud Infrastructure (OCI) while staying strictly within OCI Always Free resource limits and eliminating static long-lived OCI API keys and custom self-hosted runners from CI/CD.

## Decisions

1. **Blast-Radius Stack Separation**:
   - `bootstrap/oci`: Dedicated private versioned Object Storage state bucket + per-stack state locking policies.
   - `stacks/oci/platform`: Compartments, VCN, subnets, NSGs, Bastion, NAT/Service gateways, least-privilege IAM policies, and monthly budget alert (`1 USD` or `100 INR`).
   - `stacks/oci/data`: Retained block volume, daily incremental backup policy, and private encrypted logical backup bucket.
   - `stacks/oci/application`: Disposable A1 Flex compute host, 10 Mbps Flexible LB, and health alarms/event rules.

2. **GitHub-Hosted OIDC Federation for Both Plan and Apply**:
   - Both `plan.yml` and `apply.yml` run on ephemeral `ubuntu-24.04` runners and exchange GitHub OIDC JWTs for short-lived OCI User Principal Session Tokens (`SecurityToken`).
   - Plan jobs run in `oci-plan-<env>-<stack>` environments with read-only OCI planner permissions.
   - Apply jobs run in `oci-apply-<env>-<stack>` environments with required independent reviewers, protected `main` branch rules, and scoped writer permissions.

3. **Declarative Policy-as-Code (OPA/Conftest) + Checkov + Gitleaks + TFLint**:
   - Always Free ceilings (A1 Flex shape, ≤ 200 GB storage, 10 Mbps LB, 3-day backups) and security invariants (private VM, IMDSv2, Bastion `/32`, no public buckets, protected resource deletion blocks) are enforced automatically on every `terraform plan` JSON via `policies/*.rego`.
