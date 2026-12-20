# OCI Architecture Overview

![OCI Always Free Architecture](oci-architecture.png)

## Topology

- **Region**: Tenancy home region (e.g., `ap-hyderabad-1`).
- **Compartments**: `project` → `platform` (network/bastion), `production` (compute/LB/monitoring), `data` (retained block volume & logical backup bucket).
- **Network**:
  - Regional VCN with DNS enabled (`dns_label`).
  - Public subnet routed via Internet Gateway (Flexible Load Balancer only, NSG-isolated).
  - Private subnet routed via NAT Gateway (reserved static IPv4) and Service Gateway (Oracle Services Network).
  - SSH ingress to the private VM is restricted strictly to the OCI Bastion private endpoint `/32`.
- **Compute & Storage**:
  - Private `VM.Standard.A1.Flex` (2 OCPUs / 12 GB RAM, 50 GB boot volume, IMDSv1 disabled, PV in-transit encryption enabled).
  - Retained Always Free block volume (50–150 GB, 10 VPUs/GB, `prevent_destroy = true`) with daily incremental backups (1–3 days retention).
  - Encrypted daily PostgreSQL logical dumps (`age`) uploaded via Instance Principal to a private Standard Object Storage bucket with 3-day lifecycle expiry.
- **Ingress & Health**:
  - Always Free 10 Mbps Flexible Load Balancer with TCP passthrough + PROXY protocol v1 on ports 80/443.
  - OCI Monitoring alarms (5m down, 10m missing telemetry) and Events rules (`stop`, `terminate`) routed to OCI Notifications (email).
