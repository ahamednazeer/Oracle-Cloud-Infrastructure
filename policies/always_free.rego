package main

import rego.v1

# Helper: active managed resource changes (create or update)
active_resources contains r if {
	some r in input.resource_changes
	r.mode == "managed"
	r.change.after != null
	some action in r.change.actions
	action in {"create", "update"}
}

# 1. Compute instances must strictly stay within OCI Always Free A1 Flex limits
deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	r.change.after.shape != "VM.Standard.A1.Flex"
	msg := sprintf("%s: shape '%s' is not OCI Always Free (must be VM.Standard.A1.Flex)", [r.address, r.change.after.shape])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	some sc in r.change.after.shape_config
	sc.ocpus > 4
	msg := sprintf("%s: %v OCPUs exceeds OCI Always Free ceiling (max 4 OCPUs)", [r.address, sc.ocpus])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	some sc in r.change.after.shape_config
	sc.memory_in_gbs > 24
	msg := sprintf("%s: %v GB RAM exceeds OCI Always Free ceiling (max 24 GB)", [r.address, sc.memory_in_gbs])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	some src in r.change.after.source_details
	to_number(src.boot_volume_vpus_per_gb) != 10
	msg := sprintf("%s: boot_volume_vpus_per_gb must be 10 for Always Free", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_instance"
	some src in r.change.after.source_details
	to_number(src.boot_volume_size_in_gbs) > 200
	msg := sprintf("%s: boot volume %v GB exceeds 200 GB Always Free ceiling", [r.address, src.boot_volume_size_in_gbs])
}

# 2. Block volumes must use 10 VPUs/GB and stay within 200 GB Always Free ceiling
deny contains msg if {
	some r in active_resources
	r.type == "oci_core_volume"
	to_number(r.change.after.vpus_per_gb) != 10
	msg := sprintf("%s: vpus_per_gb must be 10 (Balanced) for Always Free", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_volume"
	to_number(r.change.after.size_in_gbs) > 200
	msg := sprintf("%s: block volume %v GB exceeds 200 GB Always Free ceiling", [r.address, r.change.after.size_in_gbs])
}

# 3. Flexible Load Balancer must stay at 10 Mbps min/max
deny contains msg if {
	some r in active_resources
	r.type == "oci_load_balancer_load_balancer"
	r.change.after.shape != "flexible"
	msg := sprintf("%s: load balancer shape must be 'flexible' for Always Free", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_load_balancer_load_balancer"
	some sd in r.change.after.shape_details
	sd.minimum_bandwidth_in_mbps != 10
	msg := sprintf("%s: flexible LB minimum_bandwidth_in_mbps must be 10 for Always Free", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_load_balancer_load_balancer"
	some sd in r.change.after.shape_details
	sd.maximum_bandwidth_in_mbps != 10
	msg := sprintf("%s: flexible LB maximum_bandwidth_in_mbps must be 10 for Always Free", [r.address])
}

# 4. Volume backup policy must be daily incremental, 1-3 days retention, same-region
deny contains msg if {
	some r in active_resources
	r.type == "oci_core_volume_backup_policy"
	r.change.after.destination_region != null
	r.change.after.destination_region != ""
	msg := sprintf("%s: cross-region block backups incur charges and are blocked", [r.address])
}

deny contains msg if {
	some r in active_resources
	r.type == "oci_core_volume_backup_policy"
	some s in r.change.after.schedules
	to_number(s.retention_seconds) > 259200
	msg := sprintf("%s: backup retention %v seconds exceeds 3-day Always Free slot cap", [r.address, s.retention_seconds])
}

# 5. Object Storage buckets must use Standard tier
deny contains msg if {
	some r in active_resources
	r.type == "oci_objectstorage_bucket"
	r.change.after.storage_tier != "Standard"
	msg := sprintf("%s: storage_tier must be Standard for Always Free", [r.address])
}
