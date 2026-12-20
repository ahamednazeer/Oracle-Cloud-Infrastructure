output "backend" {
  description = "Remote OCI backend settings (bucket, namespace, state object keys, and region)."
  value = {
    bucket    = oci_objectstorage_bucket.state.name
    namespace = data.oci_objectstorage_namespace.current.namespace
    keys      = local.keys
    region    = var.region
  }
}
