# Runbook: Bootstrap & Deploy OCI Infrastructure

## 1. GitHub Variables & Secrets (No Giant JSON Blobs)

All account-specific and sensitive values are stored as **individual GitHub Variables and Secrets** so any single value (like `ADMIN_CIDR`, `ALERT_EMAIL`, or `UBUNTU_IMAGE_NAME`) can be updated in one click without editing JSON blobs.

### Repository-Level Variables (`vars.*`)

| Variable | Description |
|---|---|
| `OCI_DOMAIN` | OCI Identity Domain origin (`https://idcs-<id>.identity.oraclecloud.com`) |
| `OCI_AUDIENCE` | OIDC audience configured on your OCI Identity Propagation Trust |
| `OCI_CLIENT_ID` | OCI OAuth confidential app client ID (override per apply env with writer client ID) |
| `OCI_REGION` | OCI home region (e.g. `ap-hyderabad-1`) |
| `OCI_NAMESPACE` | OCI Object Storage namespace |
| `OCI_STATE_BUCKET` | Remote Terraform state bucket name (override per `dev` env) |
| `OCI_AD` | Availability Domain name |
| `UBUNTU_IMAGE_NAME` | Approved Ubuntu 24.04 ARM64 platform image name |
| `PLAN_RECIPIENT` | *(Optional)* Public `age1...` key to encrypt `.tfplan` artifacts |

### Repository-Level Secrets (`secrets.*`)

| Secret | Description |
|---|---|
| `OCI_TENANCY_ID` | OCI tenancy root OCID |
| `OCI_CLIENT_SECRET` | OAuth client secret for the OCI OIDC confidential app |
| `ALERT_EMAIL` | Email recipient for budget & health notifications |
| `ADMIN_CIDR` | Single administrator IPv4 `/32` CIDR for OCI Bastion |
| `OCI_GROUP_DISCOVERY` .. `OCI_GROUP_OPERATOR` | The 7 operational IAM group OCIDs (`DISCOVERY`, `PLANNER`, `WORKLOAD`, `STORAGE`, `BACKUP`, `RECOVERY`, `OPERATOR`) |
| `SSH_PUBLIC_KEY` | OpenSSH public key for the `application` compute host |
| `BACKUP_AGE_RECIPIENT` | Public `age1...` recipient key for encrypted PostgreSQL logical backups |
| `AGE_SECRET_KEY` | *(Apply only, if `PLAN_RECIPIENT` is set)* Matching `AGE-SECRET-KEY-...` |

### Downstream Stack Output Variables (set after each stack applies)

- After **`platform`** apply: `DATA_COMPARTMENT_ID`, `PRODUCTION_COMPARTMENT_ID`, `VCN_ID`, `PUBLIC_SUBNET_ID`, `PRIVATE_SUBNET_ID`, `HOST_NSG_ID`, `LB_NSG_ID`
- After **`data`** apply: `DATA_VOLUME_ID` (and `EXISTING_VOLUME_ID` on subsequent runs)
- After **`application`** apply: `BACKUP_INSTANCE_ID` (for the second `data` pass to bind the single-instance backup dynamic group)

## 2. Deployment Order

1. **`bootstrap`** — Preview via `02 · OCI Plan` (`prod` / `bootstrap`) or apply once locally with an authenticated `SecurityToken` profile to create the remote state bucket.
2. **`platform`** — Run `02 · OCI Plan` (`prod` / `platform`) → review summary & OPA policy pass → run `03 · OCI Apply` with `plan_run_id` and `confirm=APPLY`.
3. **`data`** — Set `DATA_COMPARTMENT_ID`, then Plan → Approve → Apply.
4. **`application`** — Set `PRODUCTION_COMPARTMENT_ID`, network IDs, `DATA_VOLUME_ID`, `SSH_PUBLIC_KEY`, and `BACKUP_AGE_RECIPIENT`, then Plan → Approve → Apply.
5. **`data` (second pass)** — Set `BACKUP_INSTANCE_ID` and `EXISTING_VOLUME_ID`, then Plan → Approve → Apply.
