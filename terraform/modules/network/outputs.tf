output "egress_ipv4" { value = oci_core_public_ip.egress.ip_address }
output "egress_ip_id" { value = oci_core_public_ip.egress.id }
output "public_subnet_id" {
  value = oci_core_subnet.public.id
}
output "private_subnet_id" {
  value = oci_core_subnet.private.id
}
output "lb_nsg_id" {
  value = oci_core_network_security_group.lb.id
}
output "host_nsg_id" {
  value = oci_core_network_security_group.host.id
}
output "bastion_id" {
  value = oci_bastion_bastion.admin.id
}
output "vcn_id" {
  value = oci_core_vcn.this.id
}
