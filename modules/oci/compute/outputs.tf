output "instance_id" {
  description = "OCID of the private compute instance."
  value       = oci_core_instance.app.id
}

output "private_ip" {
  description = "Private IPv4 address of the compute instance."
  value       = oci_core_instance.app.private_ip
}
