output "backend" {
  description = "Remote OCI backend settings (bucket, namespace, state object keys, and region)."
  value = {
    bucket    = oci_objectstorage_bucket.state.name
    namespace = local.namespace
    keys      = local.keys
    region    = var.region
  }
}
