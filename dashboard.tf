# ---------------------------------------------------------------------------
# Demo Dashboard
#
# NRQL queries use `FROM $demoLogPartitions` instead of hardcoded table names.
# The macro expands at query time to the current comma-separated list of
# log partition names, so adding a new partition requires only one macro update.
#
# NOTE: Alert Conditions referencing macros are NOT supported in Limited Preview.
# ---------------------------------------------------------------------------

resource "newrelic_one_dashboard" "demo_log_dashboard" {
  name        = "Dynamic Log Partitions Demo"
  description = "Demonstrates NRQL Macros as a dynamic FROM clause alias for log partitions."
  permissions = "public_read_only"

  page {
    name = "Log Overview"

    # ------------------------------------------------------------------
    # Chart 1 — Error rate over time
    # ------------------------------------------------------------------
    widget_line {
      title  = "Error Rate (all partitions)"
      row    = 1
      column = 1
      width  = 6
      height = 3

      nrql_query {
        account_id = var.account_id
        query      = "SELECT count(*) FROM ${"$"}${var.macro_name} WHERE level = 'error' TIMESERIES AUTO"
      }
    }

    # ------------------------------------------------------------------
    # Chart 2 — Log volume by partition
    # ------------------------------------------------------------------
    widget_bar {
      title  = "Log Volume by Partition"
      row    = 1
      column = 7
      width  = 6
      height = 3

      nrql_query {
        account_id = var.account_id
        query      = "SELECT count(*) FROM ${"$"}${var.macro_name} FACET partitionName SINCE 1 hour ago"
      }
    }

    # ------------------------------------------------------------------
    # Chart 3 — Latest log messages (table)
    # ------------------------------------------------------------------
    widget_table {
      title  = "Recent Log Entries"
      row    = 4
      column = 1
      width  = 12
      height = 4

      nrql_query {
        account_id = var.account_id
        query      = "SELECT timestamp, level, message, partitionName FROM ${"$"}${var.macro_name} ORDER BY timestamp DESC LIMIT 50"
      }
    }
  }
}
