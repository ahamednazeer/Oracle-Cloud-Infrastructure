mock_provider "oci" {
  mock_data "oci_core_services" {
    defaults = {
      services = [{
        id         = "ocid1.service.oc1.ap-hyderabad-1.all"
        cidr_block = "all-hyd-services-in-oracle-services-network"
        name       = "All HYD Services In Oracle Services Network"
      }]
    }
  }
  mock_resource "oci_bastion_bastion" {
    defaults = {
      id                          = "ocid1.bastion.oc1.ap-hyderabad-1.admin"
      private_endpoint_ip_address = "10.20.2.15"
    }
  }
}

variables {
  compartment_id = "ocid1.compartment.oc1..platform"
  name           = "app-prod"
  dns_label      = "appprod"
  tags           = { Project = "app", Environment = "prod" }
  vcn_cidr       = "10.20.0.0/16"
  public_cidr    = "10.20.1.0/24"
  private_cidr   = "10.20.2.0/24"
  admin_cidr     = "198.51.100.10/32"
}

run "bastion_only_ssh_and_private_subnet" {
  command = plan

  override_resource {
    target          = oci_bastion_bastion.admin
    override_during = plan
    values = {
      id                          = "ocid1.bastion.oc1.ap-hyderabad-1.admin"
      private_endpoint_ip_address = "10.20.2.15"
    }
  }

  assert {
    condition     = oci_core_subnet.private.prohibit_public_ip_on_vnic == true
    error_message = "Private subnet must prohibit public IPs."
  }

  assert {
    condition     = oci_core_network_security_group_security_rule.ssh.source == "10.20.2.15/32"
    error_message = "SSH ingress must be locked to the Bastion private endpoint /32."
  }

  assert {
    condition     = oci_core_vcn.this.dns_label == "appprod"
    error_message = "VCN DNS label must be configured."
  }
}

run "reject_non_32_admin_cidr" {
  command = plan

  variables {
    admin_cidr = "0.0.0.0/0"
  }

  expect_failures = [var.admin_cidr]
}

run "reject_overlapping_subnets" {
  command = plan

  variables {
    private_cidr = "10.20.1.0/24"
  }

  expect_failures = [var.private_cidr]
}
