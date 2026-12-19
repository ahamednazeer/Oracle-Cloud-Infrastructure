terraform {
  backend "oci" { auth = "SecurityToken" }
  required_version = ">= 1.17.0, < 1.18.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 7.0"
    }
  }
}
provider "oci" {
  auth                = "SecurityToken"
  config_file_profile = var.profile
  region              = var.region
  tenancy_ocid        = var.tenancy_id
}
variable "cost_verified" {
  type     = bool
  default  = false
  nullable = false
  validation {
    condition     = var.cost_verified
    error_message = "Stop until fresh independent pricing and usage evidence has passed review."
  }
}
