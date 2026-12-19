mock_provider "oci" {}

variables {
  compartment_id   = "fixture"
  name             = "fixture"
  tags             = {}
  public_subnet_id = "public"
  lb_nsg_id        = "lb"
  backend_ip       = "10.0.2.9"
}

run "passthrough" {
  command = plan
  module { source = "../modules/ingress" }

  assert {
    condition     = oci_load_balancer_load_balancer.edge.shape == "flexible" && one(oci_load_balancer_load_balancer.edge.shape_details).minimum_bandwidth_in_mbps == 10 && one(oci_load_balancer_load_balancer.edge.shape_details).maximum_bandwidth_in_mbps == 10
    error_message = "Both flexible bandwidth limits must remain at 10 Mbps."
  }
  assert {
    condition = length(oci_load_balancer_listener.edge) == 2 && alltrue([for k, listener in oci_load_balancer_listener.edge :
      listener.protocol == "TCP" && contains([80, 443], listener.port) &&
      tonumber(one(listener.connection_configuration).backend_tcp_proxy_protocol_version) == 1 &&
      one(oci_load_balancer_backend_set.private_host[k].health_checker).port == listener.port &&
      oci_load_balancer_backend.private_host[k].ip_address == var.backend_ip &&
      oci_load_balancer_backend.private_host[k].port == listener.port
    ])
    error_message = "The private host needs TCP pass-through and PROXY v1 on matching ports."
  }
}

run "deny_public_backend" {
  command = plan
  module { source = "../modules/ingress" }
  variables { backend_ip = "192.0.2.1" }
  expect_failures = [var.backend_ip]
}
