mock_provider "oci" {
  override_during = plan
  mock_data "oci_core_services" {
    defaults = { services = [{ id = "fixture", cidr_block = "test-services" }] }
  }
}
run "bastion_only_ssh" {
  command = plan
  override_resource {
    target          = oci_core_nat_gateway.private
    override_during = plan
    values          = { id = "oci_core_nat_gateway.private" }
  }
  override_resource {
    target          = oci_core_service_gateway.oracle
    override_during = plan
    values          = { id = "oci_core_service_gateway.oracle" }
  }
  override_resource {
    target          = oci_core_internet_gateway.public
    override_during = plan
    values          = { id = "oci_core_internet_gateway.public" }
  }
  module { source = "../modules/network" }
  override_resource {
    target          = oci_core_public_ip.egress
    override_during = plan
    values          = { id = "reserved-id" }
  }
  assert {
    condition     = oci_core_public_ip.egress.lifetime == "RESERVED" && oci_core_nat_gateway.private.public_ip_id == "reserved-id"
    error_message = "Require the dedicated reserved address on NAT."
  }
  variables {
    bastion_ttl    = 3600
    compartment_id = "fixture"
    name           = "fixture"
    tags           = {}
    vcn_cidr       = "10.0.0.0/16"
    public_cidr    = "10.0.1.0/24"
    private_cidr   = "10.0.2.0/24"
    admin_cidr     = "192.0.2.1/32"
  }
  override_resource {
    target          = oci_bastion_bastion.admin
    override_during = plan
    values          = { private_endpoint_ip_address = "10.0.2.5" }
  }
  override_resource {
    target          = oci_core_network_security_group.lb
    override_during = plan
    values          = { id = "lb-nsg" }
  }
  override_resource {
    target          = oci_core_network_security_group.host
    override_during = plan
    values          = { id = "host-nsg" }
  }
  assert {
    condition     = oci_core_network_security_group_security_rule.ssh.source == "10.0.2.5/32" && one(one(oci_core_network_security_group_security_rule.ssh.tcp_options).destination_port_range).min == 22 && one(one(oci_core_network_security_group_security_rule.ssh.tcp_options).destination_port_range).max == 22
    error_message = "Only the Bastion private endpoint may initiate SSH."
  }
  assert {
    condition = length(oci_core_network_security_group_security_rule.public) == 2 && alltrue([for k, r in oci_core_network_security_group_security_rule.public :
      r.protocol == "6" && r.source == "0.0.0.0/0" && r.network_security_group_id == "lb-nsg" &&
      one(one(r.tcp_options).destination_port_range).min == one(one(r.tcp_options).destination_port_range).max &&
      contains([80, 443], one(one(r.tcp_options).destination_port_range).min) &&
      oci_core_network_security_group_security_rule.from_lb[k].source == "lb-nsg" &&
      oci_core_network_security_group_security_rule.to_host[k].destination == "host-nsg"
    ])
    error_message = "Only the LB may accept public HTTP and HTTPS and forward to the private host."
  }
  assert {
    condition     = oci_core_subnet.private.prohibit_public_ip_on_vnic && !oci_core_subnet.public.prohibit_public_ip_on_vnic && length(local.public_routes) == 1 && length(local.private_routes) == 2 && local.public_routes.internet.target == "oci_core_internet_gateway.public" && local.private_routes.nat.target == "oci_core_nat_gateway.private" && local.private_routes.services.target == "oci_core_service_gateway.oracle" && local.private_routes.services.type == "SERVICE_CIDR_BLOCK"
    error_message = "Isolate the private NAT and service routes from the public Internet gateway."
  }
}
