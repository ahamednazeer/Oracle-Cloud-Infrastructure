locals {
  grants = {
    discovery = ["inspect all-resources in compartment id ${var.compartments.project}"]
    planner   = [for family in ["virtual-network-family", "instance-family", "volume-family", "load-balancers", "bastion-family"] : "read ${family} in compartment id ${var.compartments.project}"]
    workload = [
      "manage instances in compartment id ${var.compartments.production}",
      "manage volume-attachments in compartment id ${var.compartments.production}",
      "manage boot-volumes in compartment id ${var.compartments.production}",
      "manage load-balancers in compartment id ${var.compartments.production}",
      "use virtual-network-family in compartment id ${var.compartments.platform}",
      "use volumes in compartment id ${var.compartments.data}"
    ]
    storage  = ["manage volumes in compartment id ${var.compartments.data} where request.permission!='VOLUME_DELETE'"]
    backup   = ["read volumes in compartment id ${var.compartments.data}", "manage volume-backups in compartment id ${var.compartments.data} where request.permission!='VOLUME_BACKUP_DELETE'"]
    recovery = ["read volume-backups in compartment id ${var.compartments.data}", "manage volumes in compartment id ${var.compartments.data} where request.permission='VOLUME_CREATE'"]
    operator = [
      "read bastion in compartment id ${var.compartments.platform}",
      "manage bastion-session in compartment id ${var.compartments.platform} where all {target.bastion.ocid='${var.bastion_id}',target.bastion-session.type='port_forwarding',target.bastion-session.port='22',target.bastion-session.ip in ['${var.private_cidr}']}"
    ]
  }
}

resource "oci_identity_policy" "roles" {
  for_each       = local.grants
  compartment_id = var.compartments.project
  name           = "${var.name}-${each.key}"
  description    = "Scoped ${each.key} access"
  statements     = [for grant in each.value : "Allow group id ${var.groups[each.key]} to ${grant}"]
  freeform_tags  = var.tags
}

resource "oci_budget_budget" "monthly" {
  compartment_id = var.tenancy_id
  target_type    = "COMPARTMENT"
  targets        = [var.tenancy_id]
  display_name   = "${var.name}-monthly"
  amount         = var.budget_amount
  reset_period   = "MONTHLY"
  freeform_tags  = var.tags
}

resource "oci_budget_alert_rule" "actual" {
  budget_id      = oci_budget_budget.monthly.id
  display_name   = "${var.name}-actual"
  type           = "ACTUAL"
  threshold      = var.budget_amount
  threshold_type = "ABSOLUTE"
  recipients     = var.alert_email
}
