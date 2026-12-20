variable "compartment_id" {
  description = "OCI compartment OCID where network resources are provisioned."
  type        = string
  nullable    = false
}

variable "name" {
  description = "Resource name prefix (typically project-environment)."
  type        = string
  nullable    = false
}

variable "dns_label" {
  description = "Alphanumeric VCN DNS label (1-15 characters, starts with a letter)."
  type        = string
  default     = "appvcn"
  nullable    = false

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,14}$", var.dns_label))
    error_message = "VCN dns_label must be 2-15 lowercase alphanumeric characters starting with a letter."
  }
}

variable "tags" {
  description = "Freeform tags applied to all networking resources."
  type        = map(string)
  nullable    = false
}

variable "vcn_cidr" {
  description = "RFC1918 IPv4 CIDR block for the regional VCN."
  type        = string
  nullable    = false

  validation {
    condition     = try(can(regex("^(10\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", var.vcn_cidr)) && tonumber(split("/", var.vcn_cidr)[1]) >= 16 && cidrhost(var.vcn_cidr, 0) == split("/", var.vcn_cidr)[0], false)
    error_message = "vcn_cidr must be a valid RFC1918 network CIDR with prefix /16 or smaller."
  }
}

variable "public_cidr" {
  description = "IPv4 CIDR block for the public ingress subnet inside the VCN."
  type        = string
  nullable    = false

  validation {
    condition = try(alltrue([
      for host in [0, -1] :
      cidrhost("${cidrhost(var.public_cidr, host)}/${split("/", var.vcn_cidr)[1]}", 0) == cidrhost(var.vcn_cidr, 0)
    ]), false)
    error_message = "The entire public_cidr subnet must fit inside vcn_cidr."
  }
}

variable "private_cidr" {
  description = "IPv4 CIDR block for the private workload subnet inside the VCN."
  type        = string
  nullable    = false

  validation {
    condition = try(
      split("/", var.private_cidr)[1] == split("/", var.public_cidr)[1] &&
      cidrhost(var.private_cidr, 0) != cidrhost(var.public_cidr, 0) &&
      cidrhost(format("%s/%s", cidrhost(var.private_cidr, 0), split("/", var.vcn_cidr)[1]), 0) == cidrhost(var.vcn_cidr, 0),
      false
    )
    error_message = "Choose distinct, equal-sized public and private subnets inside the VCN."
  }
}

variable "admin_cidr" {
  description = "Single administrator IPv4 /32 CIDR permitted to initiate OCI Bastion sessions."
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32") && var.admin_cidr != "0.0.0.0/32"
    error_message = "Supply one approved administrator IPv4 address with a /32 prefix."
  }
}

variable "feed_port" {
  description = "Optional high TCP outbound port for an external feed (null to disable)."
  type        = number
  default     = null

  validation {
    condition     = var.feed_port == null ? true : (floor(var.feed_port) == var.feed_port && var.feed_port > 1023 && var.feed_port <= 65535 && !contains([3000, 5055, 5432, 6379], var.feed_port))
    error_message = "Specify an approved high TCP feed port or null. HTTPS is already permitted."
  }
}

variable "allow_http_egress" {
  description = "Allow outbound TCP 80 from the private workload NSG (e.g., for Ubuntu apt mirrors)."
  type        = bool
  default     = false
  nullable    = false
}

variable "bastion_ttl" {
  description = "Maximum OCI Bastion session TTL in seconds (1800 to 10800)."
  type        = number
  default     = 3600
  nullable    = false

  validation {
    condition     = floor(var.bastion_ttl) == var.bastion_ttl && var.bastion_ttl >= 1800 && var.bastion_ttl <= 10800
    error_message = "Bastion TTL must be 1800 to 10800 whole seconds."
  }
}
