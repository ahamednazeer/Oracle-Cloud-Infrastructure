# OCI infrastructure

![Planned OCI network, access controls, attached storage and Terraform state](oci-architecture.png)

The diagram shows the proposed sizing. The host must handle TLS on 443 and any HTTP redirect on 80. Probes connect to the private IP on each port every 15 seconds with a 5-second timeout and three retries. No HTTP readiness path is configured. SSH ingress is limited to the Bastion private endpoint /32. Optional feed egress is disabled by default.

Vault and external registries are outside these roots. NAT uses a reserved IPv4 address. Verify the foundation placement.network.egress_ipv4 output and the actual outbound address before updating any allowlist. The NAT gateway and reservation have prevent_destroy and replacement-denial policies. Review imports first if a gateway already exists.

## Cost, health and retention

- Foundation sets a tenancy-wide monthly actual-cost alert of USD 1 or INR 100, with both currency and amount required. Verify the rate card before setting billing_currency. Budget evaluation can lag by a day and cannot stop spending.
- Workload sends a critical alarm through OCI Notifications after five minutes of down status on a running VM. Confirm the email subscription after provisioning. Separate rules report stop and terminate requests and completions for this instance. Both phases can send notifications. A second alarm watches ten minutes of absent instance_status telemetry. These signals cannot identify every provider reclamation or detect application issues. Provide alert_email privately in both roots.
- Bootstrap expires previous versions of the dedicated state bucket after 30 days and aborts incomplete multipart uploads after seven. Current state and current locks have no expiry. Back up bootstrap state separately.
- Data schedules a daily incremental volume backup at 21:00 UTC with one to three days of retention (default three). Expiration is asynchronous. Reserve an overlap slot and include other boot and block backups in the shared five-backup limit. Verify eligibility before enabling any changes.
- Keep the flexible LB for its NSG-based isolation. TCP listeners insert PROXY v1. Validate the receiver before commissioning. A source-preserving NLB would require revalidating source filters and removing the PROXY requirement.

## Logical backup handoff

The data root creates a separate private Standard bucket with three-day expiration. Enter peak encrypted bytes, all state versions and locks, other usage and headroom. Four peak dumps plus these reservations must fit the verified Standard allowance. The guard caps this at 10 billion bytes for the trial. Recheck current consumption and lifecycle lag independently. The job checks its own bucket at runtime and stops on insufficient space.

1. Start with backup_instance_id null. Pass backup_bucket, backup_namespace, max_dump_bytes and max_bucket_bytes from data to workload.backup as bucket, namespace, max_dump_bytes and max_bucket_bytes. Add only the public age recipient.
2. After approved provisioning, verify the instance ID and submit a second data plan with backup_instance_id and existing_volume_id. This binds the writer to one instance. Reconcile membership on VM replacement.
3. The timer schedules 20:00 UTC plus jitter. Install the [host prerequisites](terraform/modules/host/backup/README.md) and protected libpq profile independently. Until IAM, client tools and credentials are ready, the job fails closed. Verify a real restore before relying on it. Cloud-init runs at initial boot, not on every metadata update.

## Pipeline

Terraform 1.17.x and oracle/oci 7.32.0. Four independent [GitHub workflows](.github/workflows) control infrastructure.

1. Validation runs on main pushes, matching pull requests and manual dispatch. It uses no OCI credentials. Terraform runs mock tests only.
2. Bootstrap preview is a separate manual, read-only live plan. It checks the private versioned Standard state bucket and state policies, then stores an encrypted one-day plan artifact. It does not create the bucket.
3. Dry run is manual and runs the compartments preview plus foundation, data and workload plans together. Remote roots require the bootstrapped state bucket, fresh evidence and protected inputs. Passing plans produce encrypted one-day artifacts.
4. Apply is manually dispatched separately. It requires typed confirmation, a successful dry run at the current protected revision and a matching saved plan digest. See [runner and approval requirements](policies/README.md).

| Root | Ownership and handoff |
|---|---|
| [bootstrap](terraform/bootstrap) | Local encrypted operator storage for bootstrap state. Creates a private versioned bucket in an existing administrative compartment and scopes existing planner/writer groups to separate keys. |
| [foundation](terraform/foundation) | Project, platform, production and data compartments, group policies, regional VCN, two subnets, NSGs, gateways and Bastion. Pass the placement output to workload and its data_id to data. |
| [data](terraform/data) | Protected block volume. Pass volume_id to workload. On refresh use the verified state ID for existing_volume_id. A missing owned disk requires recovery review. |
| [workload](terraform/workload) | Private A1, boot disk, encrypted attachment and public 10 Mbps flexible load balancer. TCP 80/443 with PROXY v1. Backend must accept the header before TLS. Socket health checks only. |

The public subnet routes through the Internet Gateway. The private subnet uses NAT for outbound internet and the Service Gateway for OCI services. SSH ingress is limited to the Bastion endpoint. HTTPS egress is general. One host and one data volume provide no failover.

## Local checks

Before bootstrapping, use an encrypted operator-only directory outside the checkout for local state. After each state change, store an encrypted copy and its checksum off-host under separate recovery access. Verify the copy in isolation before relying on it. Local state encryption and backup are operator controls.

Run `bash checks/validate.sh` with Terraform, Python 3 and Node 22+ from a clean checkout. It initializes with the backend disabled, checks formatting and provider schemas and runs plan-only mocks and policy tests. See [plan controls](policies/README.md) for the gated workflow.

Copy each root's example outside Git. Empty fields and false attestations intentionally block production. Use a temporary SecurityToken profile. Keep private keys, state and plan files outside Git. Use [native OCI locking](https://developer.hashicorp.com/terraform/language/backend/oci) with a separate backend configuration per remote root derived from the approved bootstrap output. Verify IAM, lock contention and version recovery before use. Freeze writers before state recovery, preserve the latest version and check lineage and serial. Never unlock a live writer.

## Deployment holds

- No live plan or deployment has been performed. Only reviewed create-time references described in the policy documentation may defer unknown fields. Do not bypass these checks.
- Verify [permanent OCI allowances](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm), account usage, gateway and IPv4 pricing, retained versions, transfer, runner and artifact costs. Empty billing results do not confirm zero cost.
- Verify chosen AD, platform image, approved volume sizes and existing group IDs. Protect the volume independently. Any import, replacement or removal needs separate review. Host bootstrap hardens SSH and installs the backup timer without initializing disks.
