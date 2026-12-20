package main

import rego.v1

test_allow_always_free_a1_instance if {
	count(deny) == 0 with input as {"resource_changes": [{
		"address": "module.compute.oci_core_instance.app",
		"mode": "managed",
		"type": "oci_core_instance",
		"change": {
			"actions": ["create"],
			"after": {
				"shape": "VM.Standard.A1.Flex",
				"shape_config": [{"ocpus": 2, "memory_in_gbs": 12}],
				"source_details": [{"boot_volume_size_in_gbs": 50, "boot_volume_vpus_per_gb": 10}],
				"create_vnic_details": [{"assign_public_ip": false}],
				"instance_options": [{"are_legacy_imds_endpoints_disabled": true}],
				"is_pv_encryption_in_transit_enabled": true,
			},
		},
	}]}
}

test_deny_paid_compute_shape if {
	count(deny) > 0 with input as {"resource_changes": [{
		"address": "module.compute.oci_core_instance.app",
		"mode": "managed",
		"type": "oci_core_instance",
		"change": {
			"actions": ["create"],
			"after": {
				"shape": "VM.Standard.E4.Flex",
				"shape_config": [{"ocpus": 1, "memory_in_gbs": 8}],
				"source_details": [{"boot_volume_size_in_gbs": 50, "boot_volume_vpus_per_gb": 10}],
				"create_vnic_details": [{"assign_public_ip": false}],
				"instance_options": [{"are_legacy_imds_endpoints_disabled": true}],
				"is_pv_encryption_in_transit_enabled": true,
			},
		},
	}]}
}

test_deny_oversized_load_balancer if {
	count(deny) > 0 with input as {"resource_changes": [{
		"address": "module.load_balancer.oci_load_balancer_load_balancer.edge",
		"mode": "managed",
		"type": "oci_load_balancer_load_balancer",
		"change": {
			"actions": ["create"],
			"after": {
				"shape": "flexible",
				"shape_details": [{"minimum_bandwidth_in_mbps": 10, "maximum_bandwidth_in_mbps": 100}],
			},
		},
	}]}
}
