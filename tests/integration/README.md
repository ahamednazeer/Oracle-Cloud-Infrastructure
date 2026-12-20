# Integration Tests

Module and stack unit tests use native `terraform test` (`*.tftest.hcl`) with `mock_provider "oci"` so they run deterministically offline in CI without OCI credentials.

Live integration verification is performed against a `dev` OCI environment via the **OCI Plan** (`plan.yml`) and **OCI Apply** (`apply.yml`) workflows using scoped OCI OIDC federation.
