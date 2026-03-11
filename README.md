# newrelic-dynamic-log-partitions

## Overview

NRQL's `FROM` clause does not support regular expressions, which means teams that frequently add new log partitions must manually update every Dashboard and Alert that queries those partitions. This project solves that problem by using **NRQL Macros** as a dynamic alias: update one Macro and every visualization that references it is instantly updated — no manual edits required.

## Architecture

* **The Macro:** A central entity (`$demoLogPartitions`) managed via NerdGraph that holds the live list of active partitions. Updating the macro expression is the only change needed when partitions are added or removed.
* **The Dashboard:** Three visualizations that query `FROM $demoLogPartitions` instead of hardcoded table names. New partitions are automatically included the moment the macro is updated.
* **The Automation:** A fully dynamic two-stage automation. A NRQL alert condition detects `NrAuditEvent` partition create/delete events and fires a classic New Relic Workflow. That workflow POSTs a `StartWorkflowRun` mutation to trigger a **Workflow Automation** definition, which: (1) queries `logConfigurations.dataPartitionRules` to get the live partition list, and (2) calls `entityManagementUpdateNrqlMacro` with the real expression — no hardcoded values, no intermediary service required.

```
┌──────────────────────────────────────────────────────┐
│  Log Partition Created / Deleted                     │
│  → NrAuditEvent emitted                              │
└────────────────────┬─────────────────────────────────┘
                     │ triggers
                     ▼
┌──────────────────────────────────────────────────────┐
│  NRQL Alert Condition  (NrAuditEvent)                │
│  + New Relic Workflow  → StartWorkflowRun webhook    │
└────────────────────┬─────────────────────────────────┘
                     │ triggers
                     ▼
┌──────────────────────────────────────────────────────┐
│  Workflow Automation: UpdateMacroOnPartitionChange   │
│  Step 1: NerdGraph query → logConfigurations         │
│  Step 2: NerdGraph mutation → UpdateMacro            │
└────────────────────┬─────────────────────────────────┘
                     │ updates
                     ▼
┌──────────────────────────────────────────────────────┐
│  NRQL Macro  $demoLogPartitions                      │
│  expression: 'Log', 'Log_newPartition'               │
└────────────────────┬─────────────────────────────────┘
                     │ expanded at query time by
                     ▼
┌──────────────────────────────────────────────────────┐
│  Dashboard  "Dynamic Log Partitions Demo"            │
│  SELECT ... FROM $demoLogPartitions ...              │
└──────────────────────────────────────────────────────┘
```

## Prerequisites

* New Relic Account with **NRQL Macros** enabled.
* New Relic Account with **Workflow Automation** enabled (enable via **Feature Control** in the New Relic UI if not already active).
* New Relic User API Key (`NRAK-...`).
* New Relic Organization ID (visible in **Administration → General**).
* [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.3.0 installed.

## Quick Start

1. Clone the repo.
   ```bash
   git clone https://github.com/crshanks/newrelic-dynamic-log-partitions.git
   cd newrelic-dynamic-log-partitions
   ```

2. Export required environment variables (avoid committing secrets).
   ```bash
   # Read by the New Relic provider directly
   export NEW_RELIC_API_KEY="NRAK-..."
   export NEW_RELIC_REGION="US"   # or EU

   # Read by Terraform as input variables
   export TF_VAR_account_id="<your_account_id>"
   export TF_VAR_org_id="<your_org_id>"
   export TF_VAR_api_key="$NEW_RELIC_API_KEY"   # same key, used for webhook auth header
   ```

3. Optionally create a `terraform.tfvars` file for non-secret values:
   ```hcl
   account_id       = 123456789
   org_id           = "abc-123-def-456"
   region           = "US"
   macro_name       = "demoLogPartitions"
   macro_expression = "Log"
   ```

4. Initialize, plan, and apply.
   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

5. Note the outputs — `dashboard_permalink` links directly to the demo dashboard, and `workflow_id` identifies the automation workflow in **Alerts & AI → Workflows**.

<!-- BEGIN_TF_DOCS -->
<!-- END_TF_DOCS -->

## Updating the Macro Manually

The macro is updated automatically when partitions are created or deleted. To update it manually via NerdGraph:

```graphql
mutation {
  entityManagementUpdateNrqlMacro(
    id: "<MACRO_ENTITY_GUID>"
    nrqlMacroEntity: {
      expression: "'Log', 'Log_appTeam'"
    }
  ) {
    entity { id expression }
  }
}
```

## Verifying the Workflow Automation

1. Create or delete a log partition in your account (**Logs → Partition management**).
2. Within ~2 minutes, an issue opens under **Alerts & AI → Issues** for the "Log Partition Created or Deleted" condition.
3. The classic workflow fires and POSTs `StartWorkflowRun` to NerdGraph — verify under **Alerts & AI → Workflows → "Update demoLogPartitions Macro on Partition Change" → Notification log**.
4. The **Workflow Automation** definition `UpdateMacroOnPartitionChange` runs — verify under **Workflow Automation → Runs**.
5. Step 1 queries `logConfigurations.dataPartitionRules`; Step 2 calls `entityManagementUpdateNrqlMacro` with the live partition list.
6. The macro expression is updated automatically. The alert closes ~2–3 minutes later, triggering the workflow a second time to capture any additional partition changes that occurred while the alert was open, then resetting the system for the next change.

## Limitations

* **Terraform provider support:** Neither NRQL Macros nor Workflow Automation have native Terraform resources yet. Both are provisioned via `null_resource` + `local-exec` curl calls to the NerdGraph API. This means Terraform state does not track their lifecycle — changes to the macro expression or workflow definition trigger re-provisioning via the API, but `terraform destroy` will not remove them.
* **Alerts:** Macros are **not** currently supported in NRQL Alert Conditions.
* **Scope:** Macros are organization-wide but **region-specific**. Ensure `var.region` matches the region where your account resides.
* **Access Control:** Currently, all users with the `org_product_admin` role can modify macros.
* **API Key requirement:** The `entityManagementCreateNrqlMacro` mutation requires a User API Key (`NRAK-`) with access to the account. Org admin privileges alone are not sufficient.
* **Deleted partitions:** The `dataPartitionRules` API returns deleted partitions with `deleted: true`. The Workflow Automation filters these out automatically.
