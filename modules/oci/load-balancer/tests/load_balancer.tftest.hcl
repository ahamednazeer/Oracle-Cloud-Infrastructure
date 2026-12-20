mock_provider "oci" {}

variables {
  compartment_id   = "ocid1.compartment.oc1..production"
  name             = "app-prod"
  tags             = { Project = "app", Environment = "prod" }
  public_subnet_id = "ocid1.subnet.oc1.ap-hyderabad-1.public"
  lb_nsg_id        = "ocid1.networksecuritygroup.oc1.ap-hyderabad-1.lb"
  backend_ip       = "10.20.2.10"
}

run "always_free_10mbps_proxy_v1" {
  command = plan

  assert {
    condition     = oci_load_balancer_load_balancer.edge.shape == "flexible" && oci_load_balancer_load_balancer.edge.shape_details[0].maximum_bandwidth_in_mbps == 10
    error_message = "Load balancer must stay at Always Free 10 Mbps."
  }

  assert {
    condition     = oci_load_balancer_listener.edge["https"].connection_configuration[0].backend_tcp_proxy_protocol_version == 1
    error_message = "HTTPS listener must preserve client IP via PROXY v1."
  }
}

run "reject_public_backend_ip" {
  command = plan

  variables {
    backend_ip = "203.0.113.10"
  }

  expect_failures = [var.backend_ip]
}
