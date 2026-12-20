resource "oci_ons_notification_topic" "health" {
  compartment_id = local.placement.production_id
  name           = "${local.name}-health"
  freeform_tags  = local.tags
}

resource "oci_ons_subscription" "health" {
  compartment_id = local.placement.production_id
  topic_id       = oci_ons_notification_topic.health.id
  protocol       = "EMAIL"
  endpoint       = var.alert_email
  freeform_tags  = local.tags
}

resource "oci_monitoring_alarm" "down" {
  compartment_id        = local.placement.production_id
  metric_compartment_id = local.placement.production_id
  display_name          = "${local.name}-instance-down"
  namespace             = "oci_compute_infrastructure_health"
  query                 = "instance_status[1m]{resourceId = \"${module.compute.instance_id}\"}.max() > 0"
  severity              = "CRITICAL"
  pending_duration      = "PT5M"
  is_enabled            = true
  destinations          = [oci_ons_notification_topic.health.id]
  freeform_tags         = local.tags
}

resource "oci_monitoring_alarm" "missing" {
  compartment_id        = local.placement.production_id
  metric_compartment_id = local.placement.production_id
  display_name          = "${local.name}-health-missing"
  namespace             = "oci_compute_infrastructure_health"
  query                 = "instance_status[1m]{resourceId = \"${module.compute.instance_id}\"}.absent()"
  severity              = "CRITICAL"
  pending_duration      = "PT10M"
  is_enabled            = true
  destinations          = [oci_ons_notification_topic.health.id]
  freeform_tags         = local.tags
}

resource "oci_events_rule" "lifecycle" {
  for_each       = toset(["stop", "terminate"])
  compartment_id = local.placement.production_id
  display_name   = "${local.name}-${each.key}"
  is_enabled     = true
  freeform_tags  = local.tags

  condition = jsonencode({
    eventType = [
      for phase in ["begin", "end"] :
      "com.oraclecloud.computeapi.${each.key == "stop" ? "instanceaction" : "terminateinstance"}.${phase}"
    ]
    data = merge(
      { resourceId = [module.compute.instance_id] },
      each.key == "stop" ? {
        additionalDetails = { instanceActionType = ["stop", "softstop", "soft_stop", "STOP", "SOFTSTOP", "SOFT_STOP"] }
      } : {}
    )
  })

  actions {
    actions {
      action_type = "ONS"
      is_enabled  = true
      topic_id    = oci_ons_notification_topic.health.id
    }
  }
}
