terraform {
  required_version = ">= 1.17.0, < 1.18.0"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 7.0"
    }
  }
}
provider "oci" {
  auth         = "ResourcePrincipal"
  region       = var.region
  tenancy_ocid = var.tenancy_id
}
