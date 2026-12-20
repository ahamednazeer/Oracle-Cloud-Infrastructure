variable "compartment_id" {
  description = "OCI compartment OCID where the load balancer is provisioned."
  type        = string
  nullable    = false
}

variable "name" {
  description = "Resource name prefix (typically project-environment)."
  type        = string
  nullable    = false
}

variable "tags" {
  description = "Freeform tags applied to the load balancer."
  type        = map(string)
  nullable    = false
}

variable "public_subnet_id" {
  description = "Public ingress subnet OCID for the flexible load balancer."
  type        = string
  nullable    = false
}

variable "lb_nsg_id" {
  description = "Network security group OCID assigned to the load balancer."
  type        = string
  nullable    = false
}

variable "backend_ip" {
  description = "Private RFC1918 IPv4 address of the backend compute host."
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrnetmask("${var.backend_ip}/32")) && can(regex("^(10\\.|192\\.168\\.|172\\.(1[6-9]|2[0-9]|3[01])\\.)", var.backend_ip))
    error_message = "The private host must use a valid RFC1918 private IPv4 address."
  }
}
