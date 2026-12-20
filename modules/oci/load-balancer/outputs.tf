output "load_balancer_id" {
  description = "OCID of the public flexible load balancer."
  value       = oci_load_balancer_load_balancer.edge.id
}

output "public_ip" {
  description = "Public IPv4 address assigned to the flexible load balancer."
  value       = one([for address in oci_load_balancer_load_balancer.edge.ip_address_details : address.ip_address if address.is_public])
}
