# Existing groups, managed by identity administrators outside workload state.
variable "groups" {
  type = object({ discovery = string, planner = string, workload = string, storage = string, backup = string, recovery = string, operator = string })
  validation {
    condition     = length(distinct(values(var.groups))) == length(var.groups) && alltrue([for id in values(var.groups) : can(regex("^ocid1\\.group\\.[A-Za-z0-9.]+$", id))])
    error_message = "Each operational role needs a distinct approved group OCID."
  }
}
locals {
  platform   = oci_identity_compartment.scope["platform"].id
  prod       = oci_identity_compartment.scope["production"].id
  data_scope = oci_identity_compartment.scope["data"].id
  project    = oci_identity_compartment.project.id
  grants = {
    discovery = ["inspect all-resources in compartment id ${local.project}"]
    planner   = [for family in ["virtual-network-family", "instance-family", "volume-family", "load-balancers", "bastion-family"] : "read ${family} in compartment id ${local.project}"]
    workload  = ["manage instances in compartment id ${local.prod}", "manage volume-attachments in compartment id ${local.prod}", "manage boot-volumes in compartment id ${local.prod}", "manage load-balancers in compartment id ${local.prod}", "use virtual-network-family in compartment id ${local.platform}", "use volumes in compartment id ${local.data_scope}"]
    storage   = ["manage volumes in compartment id ${local.data_scope} where request.permission!='VOLUME_DELETE'"]
    backup    = ["read volumes in compartment id ${local.data_scope}", "manage volume-backups in compartment id ${local.data_scope} where request.permission!='VOLUME_BACKUP_DELETE'"]
    recovery  = ["read volume-backups in compartment id ${local.data_scope}", "manage volumes in compartment id ${local.data_scope} where request.permission='VOLUME_CREATE'"]
    operator  = ["read bastion in compartment id ${local.platform}", "manage bastion-session in compartment id ${local.platform} where all {target.bastion.ocid='${module.network.bastion_id}',target.bastion-session.type='port_forwarding',target.bastion-session.port='22',target.bastion-session.ip in ['${var.network.private_cidr}']}"]
  }
}
resource "oci_identity_policy" "roles" {
  for_each       = local.grants
  compartment_id = local.project
  name           = "${local.name}-${each.key}"
  description    = "Scoped ${each.key} access"
  statements     = [for grant in each.value : "Allow group id ${var.groups[each.key]} to ${grant}"]
  freeform_tags  = local.tags
}
