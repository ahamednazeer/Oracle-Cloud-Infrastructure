# Security Policy

## Authentication & Credentials

- CI/CD uses **GitHub OIDC → OCI Workload Identity Federation** with short-lived scoped session tokens (`SecurityToken`).
- Long-lived OCI API keys and static user credentials must never be stored in this repository or in GitHub Secrets.
- Plan jobs use read-only OCI planner roles; Apply jobs use separate scoped writer roles protected by GitHub Environment required reviewers and `main` branch protection.

## Reporting a Vulnerability

If you discover a security issue or misconfiguration in this repository, do not open a public issue. Contact the repository maintainers privately and rotate any affected OCI sessions or credentials immediately.
