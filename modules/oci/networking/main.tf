data "oci_core_services" "regional" {
  filter {
    name   = "name"
    values = ["^All .* Services In Oracle Services Network$"]
    regex  = true
  }
}

locals {
  services = one(data.oci_core_services.regional.services)
  internet = "0.0.0.0/0"
  link     = "169.254.169.254/32"

  public_routes = {
    internet = {
      target      = oci_core_internet_gateway.public.id
      destination = local.internet
      type        = "CIDR_BLOCK"
    }
  }

  private_routes = {
    nat = {
      target      = oci_core_nat_gateway.private.id
      destination = local.internet
      type        = "CIDR_BLOCK"
    }
    services = {
      target      = oci_core_service_gateway.oracle.id
      destination = local.services.cidr_block
      type        = "SERVICE_CIDR_BLOCK"
    }
  }

  web_ports = {
    redirect = 80
    https    = 443
  }

  tcp_egress_rules = merge(
    {
      https = { port = 443, destination = local.internet }
      dns   = { port = 53, destination = local.link }
      imds  = { port = 80, destination = local.link }
    },
    var.allow_http_egress ? { http = { port = 80, destination = local.internet } } : {},
    var.feed_port == null ? {} : { feed = { port = var.feed_port, destination = local.internet } }
  )
}

resource "oci_core_vcn" "this" {
  compartment_id = var.compartment_id
  display_name   = "${var.name}-vcn"
  dns_label      = var.dns_label
  cidr_blocks    = [var.vcn_cidr]
  freeform_tags  = var.tags
}

resource "oci_core_internet_gateway" "public" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-internet"
  enabled        = true
  freeform_tags  = var.tags
}

resource "oci_core_service_gateway" "oracle" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-services"
  freeform_tags  = var.tags

  services {
    service_id = local.services.id
  }
}

resource "oci_core_public_ip" "egress" {
  compartment_id = var.compartment_id
  display_name   = "${var.name}-egress"
  lifetime       = "RESERVED"
  freeform_tags  = var.tags

  lifecycle {
    prevent_destroy = true
    ignore_changes  = [private_ip_id]
  }
}

resource "oci_core_nat_gateway" "private" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-nat"
  public_ip_id   = oci_core_public_ip.egress.id
  freeform_tags  = var.tags

  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_core_route_table" "public" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-public-routes"
  freeform_tags  = var.tags

  dynamic "route_rules" {
    for_each = local.public_routes
    content {
      route_type        = "STATIC"
      destination       = route_rules.value.destination
      destination_type  = route_rules.value.type
      network_entity_id = route_rules.value.target
    }
  }
}

resource "oci_core_route_table" "private" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-private-routes"
  freeform_tags  = var.tags

  dynamic "route_rules" {
    for_each = local.private_routes
    content {
      route_type        = "STATIC"
      destination       = route_rules.value.destination
      destination_type  = route_rules.value.type
      network_entity_id = route_rules.value.target
    }
  }
}

resource "oci_core_security_list" "endpoint" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-endpoint"
  freeform_tags  = var.tags

  # OCI Bastion cannot join an NSG; its subnet needs SSH egress to private targets.
  egress_security_rules {
    protocol    = "6"
    destination = var.private_cidr
    stateless   = false

    tcp_options {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_subnet" "private" {
  compartment_id             = var.compartment_id
  vcn_id                     = oci_core_vcn.this.id
  display_name               = "${var.name}-private"
  dns_label                  = "private"
  cidr_block                 = var.private_cidr
  route_table_id             = oci_core_route_table.private.id
  security_list_ids          = [oci_core_security_list.endpoint.id]
  prohibit_public_ip_on_vnic = true
  freeform_tags              = var.tags
}

resource "oci_core_security_list" "empty" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-nsg-only"
  freeform_tags  = var.tags
}

resource "oci_core_subnet" "public" {
  compartment_id             = var.compartment_id
  vcn_id                     = oci_core_vcn.this.id
  display_name               = "${var.name}-public"
  dns_label                  = "public"
  cidr_block                 = var.public_cidr
  route_table_id             = oci_core_route_table.public.id
  security_list_ids          = [oci_core_security_list.empty.id]
  prohibit_public_ip_on_vnic = false
  freeform_tags              = var.tags
}

resource "oci_bastion_bastion" "admin" {
  compartment_id               = var.compartment_id
  name                         = "${var.name}-admin"
  target_subnet_id             = oci_core_subnet.private.id
  bastion_type                 = "STANDARD"
  dns_proxy_status             = "DISABLED"
  client_cidr_block_allow_list = [var.admin_cidr]
  max_session_ttl_in_seconds   = var.bastion_ttl
  freeform_tags                = var.tags
}

resource "oci_core_network_security_group" "host" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-host"
  freeform_tags  = var.tags
}

resource "oci_core_network_security_group" "lb" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.this.id
  display_name   = "${var.name}-lb"
  freeform_tags  = var.tags
}

resource "oci_core_network_security_group_security_rule" "public" {
  for_each                  = local.web_ports
  network_security_group_id = oci_core_network_security_group.lb.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = local.internet
  stateless                 = false
  description               = "Public ${each.key} ingress to load balancer"

  tcp_options {
    destination_port_range {
      min = each.value
      max = each.value
    }
  }
}

resource "oci_core_network_security_group_security_rule" "to_host" {
  for_each                  = local.web_ports
  network_security_group_id = oci_core_network_security_group.lb.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination_type          = "NETWORK_SECURITY_GROUP"
  destination               = oci_core_network_security_group.host.id
  stateless                 = false
  description               = "Load balancer ${each.key} egress to workload host"

  tcp_options {
    destination_port_range {
      min = each.value
      max = each.value
    }
  }
}

resource "oci_core_network_security_group_security_rule" "from_lb" {
  for_each                  = local.web_ports
  network_security_group_id = oci_core_network_security_group.host.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source_type               = "NETWORK_SECURITY_GROUP"
  source                    = oci_core_network_security_group.lb.id
  stateless                 = false
  description               = "Workload ${each.key} ingress from load balancer NSG"

  tcp_options {
    destination_port_range {
      min = each.value
      max = each.value
    }
  }
}

resource "oci_core_network_security_group_security_rule" "ssh" {
  network_security_group_id = oci_core_network_security_group.host.id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = "${oci_bastion_bastion.admin.private_endpoint_ip_address}/32"
  stateless                 = false
  description               = "SSH ingress strictly from OCI Bastion private endpoint"

  tcp_options {
    destination_port_range {
      min = 22
      max = 22
    }
  }
}

resource "oci_core_network_security_group_security_rule" "tcp_out" {
  for_each                  = local.tcp_egress_rules
  network_security_group_id = oci_core_network_security_group.host.id
  direction                 = "EGRESS"
  protocol                  = "6"
  destination               = each.value.destination
  stateless                 = false
  description               = "Workload TCP egress: ${each.key}"

  tcp_options {
    destination_port_range {
      min = each.value.port
      max = each.value.port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "udp_out" {
  for_each                  = { dns = 53, ntp = 123 }
  network_security_group_id = oci_core_network_security_group.host.id
  direction                 = "EGRESS"
  protocol                  = "17"
  destination               = local.link
  stateless                 = false
  description               = "Workload UDP egress: ${each.key}"

  udp_options {
    destination_port_range {
      min = each.value
      max = each.value
    }
  }
}
