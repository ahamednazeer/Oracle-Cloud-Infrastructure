output "placement" {
  description = "Compartment and networking outputs consumed by downstream data and application stacks."
  value = {
    project_id    = oci_identity_compartment.project.id
    platform_id   = oci_identity_compartment.scope["platform"].id
    production_id = oci_identity_compartment.scope["production"].id
    data_id       = oci_identity_compartment.scope["data"].id
    network = {
      vcn_id            = module.networking.vcn_id
      public_subnet_id  = module.networking.public_subnet_id
      private_subnet_id = module.networking.private_subnet_id
      lb_nsg_id         = module.networking.lb_nsg_id
      host_nsg_id       = module.networking.host_nsg_id
      bastion_id        = module.networking.bastion_id
      egress_ipv4       = module.networking.egress_ipv4
      egress_ip_id      = module.networking.egress_ip_id
    }
  }
}
