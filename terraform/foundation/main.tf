variable "network" {
  type = object({
    vcn_cidr     = string
    public_cidr  = string
    private_cidr = string
    admin_cidr   = string
    feed_port    = optional(number)
    bastion_ttl  = optional(number, 3600)
  })
  validation {
    condition = try(
      can(regex("^(10\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", var.network.vcn_cidr)) &&
      tonumber(split("/", var.network.vcn_cidr)[1]) >= 16 &&
      tonumber(split("/", var.network.public_cidr)[1]) <= 28 &&
      tonumber(split("/", var.network.public_cidr)[1]) >= tonumber(split("/", var.network.vcn_cidr)[1]) &&
      cidrhost(var.network.vcn_cidr, 0) == split("/", var.network.vcn_cidr)[0] &&
      cidrhost(var.network.public_cidr, 0) == split("/", var.network.public_cidr)[0] &&
      cidrhost(var.network.private_cidr, 0) == split("/", var.network.private_cidr)[0] &&
      split("/", var.network.private_cidr)[1] == split("/", var.network.public_cidr)[1] &&
      cidrhost(var.network.private_cidr, 0) != cidrhost(var.network.public_cidr, 0) &&
      cidrhost(format("%s/%s", split("/", var.network.private_cidr)[0], split("/", var.network.vcn_cidr)[1]), 0) == cidrhost(var.network.vcn_cidr, 0) &&
      cidrhost(format("%s/%s", split("/", var.network.public_cidr)[0], split("/", var.network.vcn_cidr)[1]), 0) == cidrhost(var.network.vcn_cidr, 0) &&
    endswith(var.network.admin_cidr, "/32") && cidrnetmask(var.network.admin_cidr) == "255.255.255.255" && var.network.admin_cidr != "0.0.0.0/32", false)
    error_message = "Choose two distinct equal-prefix subnets inside the private VCN and a single administrator IPv4 /32."
  }
  validation {
    condition     = var.network.bastion_ttl >= 1800 && var.network.bastion_ttl <= 10800 && floor(var.network.bastion_ttl) == var.network.bastion_ttl && (var.network.feed_port == null ? true : var.network.feed_port >= 1024 && var.network.feed_port <= 65535 && floor(var.network.feed_port) == var.network.feed_port && !contains([3000, 5055, 5432, 6379], var.network.feed_port))
    error_message = "Invalid Bastion session length or optional outbound feed port."
  }
}

resource "oci_identity_compartment" "project" {
  compartment_id = var.tenancy_id
  name           = local.name
  description    = "Project boundary for ${local.name}"
  freeform_tags  = local.tags
  enable_delete  = false
  lifecycle { prevent_destroy = true }
}
resource "oci_identity_compartment" "scope" {
  for_each       = toset(["platform", "production", "data"])
  compartment_id = oci_identity_compartment.project.id
  name           = "${local.name}-${each.key}"
  description    = "Ownership boundary for ${each.key}"
  freeform_tags  = local.tags
  enable_delete  = false
  lifecycle { prevent_destroy = true }
}
module "network" {
  source         = "../modules/network"
  compartment_id = oci_identity_compartment.scope["platform"].id
  name           = local.name
  tags           = local.tags
  vcn_cidr       = var.network.vcn_cidr
  public_cidr    = var.network.public_cidr
  private_cidr   = var.network.private_cidr
  admin_cidr     = var.network.admin_cidr
  feed_port      = var.network.feed_port
  bastion_ttl    = var.network.bastion_ttl
}
output "placement" {
  value = { production_id = oci_identity_compartment.scope["production"].id, data_id = oci_identity_compartment.scope["data"].id, network = module.network }
}
