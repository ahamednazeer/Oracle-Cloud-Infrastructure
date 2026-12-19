terraform {
  required_providers {
    oci = {
      source = "oracle/oci"
    }
  }
}

variable "compartment_id" { type = string }
variable "name" { type = string }
variable "tags" { type = map(string) }
variable "public_subnet_id" { type = string }
variable "lb_nsg_id" { type = string }
variable "backend_ip" {
  type     = string
  nullable = false
  validation {
    condition     = can(cidrnetmask("${var.backend_ip}/32")) && can(regex("^(10\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", var.backend_ip))
    error_message = "The private host must use the host's private IPv4 address."
  }
}

locals {
  ports = { redirect = 80, https = 443 }
}

resource "oci_load_balancer_load_balancer" "edge" {
  compartment_id             = var.compartment_id
  display_name               = "${var.name}-edge"
  subnet_ids                 = [var.public_subnet_id]
  network_security_group_ids = [var.lb_nsg_id]
  is_private                 = false
  freeform_tags              = var.tags
  shape                      = "flexible"
  shape_details {
    minimum_bandwidth_in_mbps = 10
    maximum_bandwidth_in_mbps = 10
  }
}

resource "oci_load_balancer_backend_set" "private_host" {
  for_each         = local.ports
  load_balancer_id = oci_load_balancer_load_balancer.edge.id
  name             = "${var.name}-${each.key}"
  policy           = "ROUND_ROBIN"

  # This checks socket reachability only. Verify application readiness separately.
  health_checker {
    protocol          = "TCP"
    port              = each.value
    interval_ms       = 15000
    timeout_in_millis = 5000
    retries           = 3
  }
}

resource "oci_load_balancer_backend" "private_host" {
  for_each         = local.ports
  load_balancer_id = oci_load_balancer_load_balancer.edge.id
  backendset_name  = oci_load_balancer_backend_set.private_host[each.key].name
  ip_address       = var.backend_ip
  port             = each.value
}

resource "oci_load_balancer_listener" "edge" {
  for_each                 = local.ports
  load_balancer_id         = oci_load_balancer_load_balancer.edge.id
  name                     = "${var.name}-${each.key}"
  default_backend_set_name = oci_load_balancer_backend_set.private_host[each.key].name
  port                     = each.value
  protocol                 = "TCP"

  # Accept PROXY v1 at the private host only from the dedicated LB subnet, before TLS.
  connection_configuration {
    backend_tcp_proxy_protocol_version = 1
    idle_timeout_in_seconds            = 600
  }
}

output "public_ip" {
  value = one([for address in oci_load_balancer_load_balancer.edge.ip_address_details : address.ip_address if address.is_public])
}
