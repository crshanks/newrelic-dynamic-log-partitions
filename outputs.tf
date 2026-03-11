output "macro_name" {
  description = "The name of the NRQL Macro (referenced in NRQL as $<name>)."
  value       = var.macro_name
}

output "macro_entity_id" {
  description = "The entity GUID of the NRQL Macro."
  value       = trimspace(data.local_file.macro_guid.content)
}

output "dashboard_guid" {
  description = "The GUID of the demo dashboard."
  value       = newrelic_one_dashboard.demo_log_dashboard.guid
}

output "dashboard_permalink" {
  description = "Direct URL to the demo dashboard in New Relic."
  value       = newrelic_one_dashboard.demo_log_dashboard.permalink
}

output "webhook_destination_id" {
  description = "The ID of the Webhook notification destination used to trigger macro updates."
  value       = newrelic_notification_destination.macro_update_webhook.id
}

output "alert_policy_id" {
  description = "The ID of the alert policy that detects log partition changes."
  value       = newrelic_alert_policy.log_partition_changes.id
}

output "workflow_id" {
  description = "The ID of the classic workflow that fires on NrAuditEvent and triggers the Workflow Automation definition."
  value       = newrelic_workflow.update_macro_on_partition_change.id
}

output "workflow_automation_name" {
  description = "The name of the Workflow Automation definition that dynamically queries partitions and updates the macro."
  value       = local.workflow_automation_name
}
