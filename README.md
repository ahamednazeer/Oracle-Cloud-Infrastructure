# Oracle Cloud Infrastructure (OCI) — Always Free Production IaC

Production-grade Terraform Infrastructure as Code and GitHub Actions CI/CD pipeline for **OCI Always Free** workloads using **GitHub OIDC → OCI Workload Identity Federation**.

![OCI Architecture](docs/architecture/oci-architecture.png)

## Repository Structure

```text
.
├── bootstrap/oci/             # Remote state bucket, lifecycle rules, and per-stack state IAM
├── modules/oci/               # Reusable, unit-tested OCI Terraform modules
│   ├── networking/            # Regional VCN, subnets, IGW/NAT/Service GW, Bastion, NSGs
│   ├── security/              # Least-privilege IAM role policies & monthly budget alert
│   ├── compute/               # Private Always Free A1 Flex VM, cloud-init & backup timer
│   ├── load-balancer/         # Always Free 10 Mbps Flexible LB (TCP + PROXY v1)
│   └── database/              # Retained block volume, daily backups & encrypted logical bucket
├── stacks/oci/                # Root Terraform stacks (blast-radius isolated)
│   ├── platform/              # Compartments + networking + security
│   ├── data/                  # Persistent block storage & backup bucket
│   └── application/           # Compute host, load balancer, monitoring alarms & events
├── environments/oci/          # Per-environment variable & backend templates (dev, prod)
├── policies/                  # OPA / Conftest Rego policies (Always Free + Security) & tests
├── pipelines/                 # OIDC session exchange, plan/apply scripts & templates
├── tests/                     # Compliance and integration test documentation
├── scripts/                   # Local pre-flight validation runner
└── docs/                      # Architecture overview, ADRs, and deployment runbooks
```

## CI/CD Quality Gates

| Stage | Tools | Workflow |
|---|---|---|
| **Validation** | `terraform fmt`, `terraform validate`, **TFLint** | [ci.yml](.github/workflows/ci.yml) |
| **Security Scanning** | **Gitleaks**, **Checkov** | [ci.yml](.github/workflows/ci.yml) |
| **Module & Stack Testing** | **Terraform Test** (`*.tftest.hcl`), Node & Python unit tests | [ci.yml](.github/workflows/ci.yml) |
| **Policy Checks** | **OPA / Conftest** (`policies/*.rego`) | [ci.yml](.github/workflows/ci.yml), [plan.yml](.github/workflows/plan.yml), [apply.yml](.github/workflows/apply.yml) |
| **Live Plan & Apply** | **OCI OIDC Federation** (`SecurityToken`) + GitHub Environment Approvals | [plan.yml](.github/workflows/plan.yml), [apply.yml](.github/workflows/apply.yml) |

## Quick Start (Local Validation)

```bash
bash scripts/check-local.sh
```

See [docs/runbooks/bootstrap-and-deploy.md](docs/runbooks/bootstrap-and-deploy.md) for OCI OIDC federation setup and ordered stack deployment.
