output "instance_id" {
  description = "OCID of the private Always Free compute instance."
  value       = module.compute.instance_id

  precondition {
    condition     = (var.host.fd == null || contains(data.oci_identity_fault_domains.placement.fault_domains[*].name, var.host.fd)) && local.disk.availability_domain == local.ad && local.disk.compartment_id == local.placement.data_id && local.disk.state == "AVAILABLE" && local.disk.display_name == "${local.name}-data"
    error_message = "Wrong fault domain or retained data volume ownership."
  }

  precondition {
    condition     = try(local.disk.size_in_gbs + var.host.boot_gb <= 200 && var.host.boot_gb <= data.oci_limits_resource_availability.storage.available + sum(concat([0], local.boot_credit)), false)
    error_message = "Combined boot + data volume exceeds 200 GB Always Free ceiling."
  }
}

output "public_ip" {
  description = "Public IPv4 address of the 10 Mbps flexible load balancer."
  value       = module.load_balancer.public_ip
}
