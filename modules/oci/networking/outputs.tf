output "vcn_id" {
  description = "OCID of the regional VCN."
  value       = oci_core_vcn.this.id
}

output "public_subnet_id" {
  description = "OCID of the public ingress subnet."
  value       = oci_core_subnet.public.id
}

output "private_subnet_id" {
  description = "OCID of the private workload subnet."
  value       = oci_core_subnet.private.id
}

output "lb_nsg_id" {
  description = "OCID of the load balancer network security group."
  value       = oci_core_network_security_group.lb.id
}

output "host_nsg_id" {
  description = "OCID of the workload host network security group."
  value       = oci_core_network_security_group.host.id
}

output "bastion_id" {
  description = "OCID of the OCI Bastion service."
  value       = oci_bastion_bastion.admin.id
}

output "egress_ipv4" {
  description = "Reserved static IPv4 address used by the NAT Gateway."
  value       = oci_core_public_ip.egress.ip_address
}

output "egress_ip_id" {
  description = "OCID of the reserved NAT Gateway public IP."
  value       = oci_core_public_ip.egress.id
}
