variable "private_cidr" {
  validation {
    condition = try(
      split("/", var.private_cidr)[1] == split("/", var.public_cidr)[1] &&
      cidrhost(var.private_cidr, 0) != cidrhost(var.public_cidr, 0) &&
    cidrhost(format("%s/%s", cidrhost(var.private_cidr, 0), split("/", var.vcn_cidr)[1]), 0) == cidrhost(var.vcn_cidr, 0), false)
    error_message = "Choose distinct, equal-sized subnets in the VCN."
  }
  type     = string
  nullable = false
}
variable "compartment_id" {
  type     = string
  nullable = false
}
variable "name" {
  type     = string
  nullable = false
}
variable "tags" {
  type     = map(string)
  nullable = false
}
variable "vcn_cidr" {
  type     = string
  nullable = false
}
variable "public_cidr" {
  type     = string
  nullable = false
  validation {
    condition = try(alltrue([
      for host in [0, -1] :
      cidrhost("${cidrhost(var.public_cidr, host)}/${split("/", var.vcn_cidr)[1]}", 0) == cidrhost(var.vcn_cidr, 0)
    ]), false)
    error_message = "The whole subnet must fit inside the VCN."
  }
}
variable "admin_cidr" {
  type     = string
  nullable = false
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32") && var.admin_cidr != "0.0.0.0/32"
    error_message = "Supply one approved administrator IPv4 address with a /32 prefix."
  }
}
variable "feed_port" {
  type    = number
  default = null
  validation {
    condition     = var.feed_port == null ? true : (floor(var.feed_port) == var.feed_port && var.feed_port > 1023 && var.feed_port <= 65535 && !contains([3000, 5055, 5432, 6379], var.feed_port))
    error_message = "Specify an approved high TCP feed port or null. HTTPS is already permitted."
  }
}
variable "bastion_ttl" {
  type     = number
  nullable = false
  validation {
    condition     = floor(var.bastion_ttl) == var.bastion_ttl && var.bastion_ttl >= 1800 && var.bastion_ttl <= 10800
    error_message = "Bastion TTL must be 1800 to 10800 whole seconds."
  }
}
