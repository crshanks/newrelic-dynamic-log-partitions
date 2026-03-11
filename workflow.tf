# ---------------------------------------------------------------------------
# Alert-triggered Workflow
#
# Detects log partition create/delete events via NrAuditEvent and triggers
# the Workflow Automation definition (workflow_automation.tf) which dynamically
# queries the current partition list and updates the macro.
#
# How it works:
#   1. A log partition is created or deleted in the account.
#   2. New Relic emits an NrAuditEvent with actionIdentifier
#      'account.create_log_custom_index_rule' or 'account.delete_log_custom_index_rule'.
#   3. The NRQL alert condition detects this and opens an issue.
#   4. The newrelic_workflow fires the notification channel, which POSTs a
#      StartWorkflowRun mutation to NerdGraph.
#   5. The Workflow Automation definition runs:
#      a. Queries logConfigurations.partitions to get the live partition list.
#      b. Calls entityManagementUpdateNrqlMacro with the real expression.
#   6. The macro is updated — all dashboards immediately reflect the new list.
# ---------------------------------------------------------------------------

locals {
  nerdgraph_endpoint = var.region == "EU" ? "https://api.eu.newrelic.com/graphql" : "https://api.newrelic.com/graphql"

  # Payload to trigger the Workflow Automation definition via StartWorkflowRun.
  start_workflow_payload = jsonencode({
    query = "mutation { workflowAutomationStartWorkflowRun(scope: {id: \"${var.account_id}\"}, definition: {name: \"UpdateMacroOnPartitionChange\"}) { runId } }"
  })
}

# ------------------------------------------------------------------
# Notification Destination — Webhook to New Relic NerdGraph API
# ------------------------------------------------------------------
resource "newrelic_notification_destination" "macro_update_webhook" {
  name = "NerdGraph — StartWorkflowRun Webhook"
  type = "WEBHOOK"

  property {
    key   = "url"
    value = local.nerdgraph_endpoint
  }

  # Authenticate with a New Relic User API Key sent as a custom header.
  # Set via TF_VAR_api_key (same value as NEW_RELIC_API_KEY).
  auth_custom_header {
    key   = "Api-Key"
    value = var.api_key
  }
}

# ------------------------------------------------------------------
# Notification Channel — wires the destination to a specific payload
# ------------------------------------------------------------------
resource "newrelic_notification_channel" "macro_update_channel" {
  name           = "Trigger UpdateMacroOnPartitionChange Workflow"
  type           = "WEBHOOK"
  destination_id = newrelic_notification_destination.macro_update_webhook.id
  product        = "IINT" # Incident Intelligence / Workflows

  property {
    key   = "payload"
    value = local.start_workflow_payload
  }

  property {
    key   = "headers"
    value = jsonencode({ "Content-Type" = "application/json" })
  }
}

# ------------------------------------------------------------------
# Alert Policy — groups the log partition change condition
# ------------------------------------------------------------------
resource "newrelic_alert_policy" "log_partition_changes" {
  name                = "Log Partition Changes"
  incident_preference = "PER_CONDITION"
}

# ------------------------------------------------------------------
# NRQL Alert Condition — fires on partition create or delete
# ------------------------------------------------------------------
resource "newrelic_nrql_alert_condition" "log_partition_change" {
  account_id = var.account_id
  policy_id  = newrelic_alert_policy.log_partition_changes.id
  name       = "Log Partition Created or Deleted"
  type       = "static"
  enabled    = true

  nrql {
    query = "SELECT count(*) FROM NrAuditEvent WHERE actionIdentifier IN ('account.create_log_custom_index_rule', 'account.delete_log_custom_index_rule')"
  }

  critical {
    operator              = "above"
    threshold             = 0
    threshold_duration    = 60
    threshold_occurrences = "at_least_once"
  }

  fill_option        = "static"
  fill_value         = 0
  aggregation_window = 60
  aggregation_method = "event_timer"
  aggregation_timer  = 60
  expiration_duration            = 300
  open_violation_on_expiration   = false
  close_violations_on_expiration = true
}

# ------------------------------------------------------------------
# Workflow — wires the alert policy to the UpdateMacro webhook
# ------------------------------------------------------------------
resource "newrelic_workflow" "update_macro_on_partition_change" {
  name                  = "Update demoLogPartitions Macro on Partition Change"
  muting_rules_handling = "NOTIFY_ALL_ISSUES"
  enabled               = true

  issues_filter {
    name = "Log partition policy filter"
    type = "FILTER"

    predicate {
      attribute = "labels.policyIds"
      operator  = "EXACTLY_MATCHES"
      values    = [tostring(newrelic_alert_policy.log_partition_changes.id)]
    }
  }

  destination {
    channel_id            = newrelic_notification_channel.macro_update_channel.id
    notification_triggers = ["ACTIVATED", "CLOSED"]
  }
}
