package main

import rego.v1

test_deny_public_ssh_nsg_rule if {
	count(deny) > 0 with input as {"resource_changes": [{
		"address": "module.networking.oci_core_network_security_group_security_rule.ssh",
		"mode": "managed",
		"type": "oci_core_network_security_group_security_rule",
		"change": {
			"actions": ["create"],
			"after": {
				"direction": "INGRESS",
				"source": "0.0.0.0/0",
				"tcp_options": [{"destination_port_range": [{"min": 22, "max": 22}]}],
			},
		},
	}]}
}

test_deny_public_bucket if {
	count(deny) > 0 with input as {"resource_changes": [{
		"address": "oci_objectstorage_bucket.state",
		"mode": "managed",
		"type": "oci_objectstorage_bucket",
		"change": {
			"actions": ["create"],
			"after": {
				"access_type": "ObjectRead",
				"storage_tier": "Standard",
			},
		},
	}]}
}

test_deny_protected_volume_deletion if {
	count(deny) > 0 with input as {"resource_changes": [{
		"address": "module.database.oci_core_volume.data",
		"mode": "managed",
		"type": "oci_core_volume",
		"change": {
			"actions": ["delete"],
			"after": null,
		},
	}]}
}

test_deny_tenancy_wide_iam if {
	count(deny) > 0 with input as {"resource_changes": [{
		"address": "module.security.oci_identity_policy.roles",
		"mode": "managed",
		"type": "oci_identity_policy",
		"change": {
			"actions": ["create"],
			"after": {
				"statements": ["Allow any-user to manage all-resources in tenancy"],
			},
		},
	}]}
}
