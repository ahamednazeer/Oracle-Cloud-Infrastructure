# Runbook: Bootstrap & Deploy OCI Infrastructure

## 1. GitHub Environments Configuration

No OCIDs, namespaces, domain URLs, client IDs, emails, or IP addresses are hardcoded in Git. Generic structural values live in `environments/oci/<env>/<stack>.tfvars`, while all account-specific and sensitive values are supplied via GitHub Variables and Secrets.

Create GitHub Environments per environment/stack:
- `oci-plan-prod-bootstrap`, `oci-plan-prod-platform`, `oci-plan-prod-data`, `oci-plan-prod-application`
- `oci-apply-prod-platform`, `oci-apply-prod-data`, `oci-apply-prod-application` (configure **Required reviewers**, **Prevent self-review**, and **Deployment branch: `main` only**)

*(Repeat with `dev` for non-production environments.)*

### Required GitHub Variables & Secrets

| Name | Type | Description |
|---|---|---|
| `OCI_DOMAIN` | Variable | OCI Identity Domain origin (`https://idcs-<id>.identity.oraclecloud.com`) |
| `OCI_AUDIENCE` | Variable | OIDC audience configured on your OCI Identity Propagation Trust |
| `OCI_CLIENT_ID` | Variable | OCI OAuth confidential app client ID (read-only for plan, writer for apply) |
| `OCI_REGION` | Variable | OCI home region (e.g. `ap-hyderabad-1`) |
| `OCI_STATE_BUCKET` | Variable | Remote Terraform state bucket name (not needed for `bootstrap`) |
| `OCI_NAMESPACE` | Variable | OCI Object Storage namespace (not needed for `bootstrap`) |
| `PLAN_RECIPIENT` | Variable | *(Optional)* Public `age1...` key to encrypt `.tfplan` artifacts |
| `OCI_TENANCY_ID` | Secret | OCI tenancy root OCID (`ocid1.tenancy...`) |
| `OCI_CLIENT_SECRET` | Secret | OAuth client secret for the OCI OIDC confidential app |
| `AGE_SECRET_KEY` | Secret | *(Apply only, if `PLAN_RECIPIENT` is set)* Matching `AGE-SECRET-KEY-...` |
| `SECRET_VARS_JSON` | Secret | JSON object of account-specific & sensitive Terraform variables (see below) |

### `SECRET_VARS_JSON` Shapes by Stack

- **`bootstrap`**:
  ```json
  {
    "state_compartment_id": "<ADMIN_COMPARTMENT_OR_TENANCY_OCID>",
    "bucket_name": "<STATE_BUCKET_NAME>",
    "state_groups": {
      "platform": { "planner": "<GROUP_OCID>", "writer": "<GROUP_OCID>" },
      "data": { "planner": "<GROUP_OCID>", "writer": "<GROUP_OCID>" },
      "application": { "planner": "<GROUP_OCID>", "writer": "<GROUP_OCID>" }
    }
  }
  ```
- **`platform`**:
  ```json
  {
    "alert_email": "you@example.com",
    "groups": {
      "discovery": "<GROUP_OCID>",
      "planner": "<GROUP_OCID>",
      "workload": "<GROUP_OCID>",
      "storage": "<GROUP_OCID>",
      "backup": "<GROUP_OCID>",
      "recovery": "<GROUP_OCID>",
      "operator": "<GROUP_OCID>"
    },
    "network": {
      "dns_label": "aitraderprod",
      "vcn_cidr": "10.20.0.0/16",
      "public_cidr": "10.20.1.0/24",
      "private_cidr": "10.20.2.0/24",
      "admin_cidr": "<YOUR_PUBLIC_IP>/32",
      "allow_http_egress": false,
      "bastion_ttl": 3600
    }
  }
  ```
- **`data`**:
  ```json
  {
    "ad": "<AVAILABILITY_DOMAIN>",
    "data_id": "<platform placement.data_id>",
    "existing_volume_id": null,
    "backup_instance_id": null
  }
  ```
- **`application`**:
  ```json
  {
    "alert_email": "you@example.com",
    "volume_id": "<data volume_id>",
    "placement": {
      "production_id": "<platform placement.production_id>",
      "data_id": "<platform placement.data_id>",
      "network": {
        "vcn_id": "<platform network.vcn_id>",
        "public_subnet_id": "<platform network.public_subnet_id>",
        "private_subnet_id": "<platform network.private_subnet_id>",
        "host_nsg_id": "<platform network.host_nsg_id>",
        "lb_nsg_id": "<platform network.lb_nsg_id>"
      }
    },
    "host": {
      "ad": "<AVAILABILITY_DOMAIN>",
      "fd": "FAULT-DOMAIN-1",
      "image_name": "<UBUNTU_24_04_AARCH64_IMAGE>",
      "shape": "VM.Standard.A1.Flex",
      "ocpus": 2,
      "memory_gb": 12,
      "boot_gb": 50,
      "ssh_public_key": "ssh-ed25519 AAAA... you@host"
    },
    "backup": {
      "bucket": "<LOGICAL_BACKUP_BUCKET>",
      "namespace": "<OBJECT_STORAGE_NAMESPACE>",
      "recipient": "age1...",
      "max_dump_bytes": 500000000,
      "max_bucket_bytes": 2000000000
    }
  }
  ```

## 2. Deployment Order

1. **`bootstrap`** — Preview via `02 · OCI Plan` (`stack=bootstrap`), or apply once locally using an authenticated `SecurityToken` profile to create the remote state bucket.
2. **`platform`** — Run `02 · OCI Plan` (`prod` / `platform`) → review summary & OPA policy pass → run `03 · OCI Apply` with `plan_run_id` and `confirm=APPLY`.
3. **`data`** — Update `data` `SECRET_VARS_JSON` with `data_id`, then Plan → Approve → Apply.
4. **`application`** — Update `application` `SECRET_VARS_JSON` with `placement` and `volume_id`, then Plan → Approve → Apply.
5. **`data` (second pass)** — Set `backup_instance_id` to `application.instance_id` and `existing_volume_id` to `data.volume_id`, then Plan → Approve → Apply.
