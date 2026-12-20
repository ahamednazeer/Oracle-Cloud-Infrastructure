package main

import rego.v1

# Protected stateful/network resource types that must not be deleted or replaced via CI
protected_types := {
	"oci_core_volume",
	"oci_core_nat_gateway",
	"oci_core_public_ip",
	"oci_identity_compartment",
	"oci_objectstorage_bucket",
}

deny contains msg if {
	some r in input.resource_changes
	r.mode == "managed"
	r.type in protected_types
	"delete" in r.change.actions
	msg := sprintf("%s: deletion or replacement of protected resource type '%s' is prohibited", [r.address, r.type])
}

# 1. Compute instances must remain private with IMDSv1 disabled and PV encryption enabled
deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	some nic in r.change.after.create_vnic_details
	nic.assign_public_ip != false
	nic.assign_public_ip != "false"
	msg := sprintf("%s: compute instances must never be assigned a public IP", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	some opt in r.change.after.instance_options
	opt.are_legacy_imds_endpoints_disabled != true
	msg := sprintf("%s: legacy IMDSv1 endpoints must be disabled", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	r.change.after.is_pv_encryption_in_transit_enabled != true
	msg := sprintf("%s: paravirtualized in-transit encryption must be enabled", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_volume_attachment"
	r.change.after.is_pv_encryption_in_transit_enabled != true
	msg := sprintf("%s: volume attachment in-transit encryption must be enabled", [r.address])
}

# 2. Object Storage buckets must never allow public access
deny contains msg if {
	some r in active_resources
	r.type == "oci_objectstorage_bucket"
	r.change.after.access_type != "NoPublicAccess"
	msg := sprintf("%s: Object Storage bucket must enforce NoPublicAccess", [r.address])
}

# 3. OCI Bastion must restrict clients to single /32 CIDRs (never 0.0.0.0/0)
deny contains msg if {
	some r in active_resources
	r.type == "oci_bastion_bastion"
	some cidr in r.change.after.client_cidr_block_allow_list
	not endswith(cidr, "/32")
	msg := sprintf("%s: Bastion client CIDR '%s' must be a /32 address", [r.address, cidr])
}

# 4. No public 0.0.0.0/0 SSH (port 22) ingress on NSGs
deny contains msg if {
	some r in active_resources
	r.type == "oci_core_network_security_group_security_rule"
	r.change.after.direction == "INGRESS"
	r.change.after.source == "0.0.0.0/0"
	some tcp in r.change.after.tcp_options
	some pr in tcp.destination_port_range
	pr.min <= 22
	pr.max >= 22
	msg := sprintf("%s: public SSH (port 22) ingress from 0.0.0.0/0 is prohibited", [r.address])
}

# 5. No overly broad IAM statements (tenancy-wide, any-user, or manage all-resources)
deny contains msg if {
	some r in active_resources
	r.type == "oci_identity_policy"
	some stmt in r.change.after.statements
	stmt != null
	regex.match(`(?i)(any-user|in tenancy|manage all-resources)`, stmt)
	msg := sprintf("%s: overly broad IAM statement prohibited: %s", [r.address, stmt])
}
