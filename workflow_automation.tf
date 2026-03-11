# ---------------------------------------------------------------------------
# Workflow Automation Definition
#
# Uses the New Relic Workflow Automation API to create a two-step workflow:
#   1. getPartitions  — queries logConfigurations.partitions via NerdGraph to
#                       build the current comma-separated partition list
#   2. updateMacro    — calls entityManagementUpdateNrqlMacro with the live
#                       expression from step 1
#
# This workflow is triggered by the classic newrelic_workflow (workflow.tf)
# which fires on the NrAuditEvent alert and POSTs a StartWorkflowRun mutation
# to kick off this automation.
#
# The workflow definition is submitted as base64-encoded YAML via the
# workflowAutomationCreateWorkflowDefinition NerdGraph mutation.
# ---------------------------------------------------------------------------

locals {
  workflow_automation_name = "UpdateMacroOnPartitionChange"

  workflow_automation_yaml = <<-YAML
name: UpdateMacroOnPartitionChange
description: Queries all log partitions and updates the demoLogPartitions NRQL Macro expression to reflect the current partition list

workflowInputs:
  accountId:
    type: Int
    defaultValue: ${var.account_id}
  macroId:
    type: String
    defaultValue: "${trimspace(data.local_file.macro_guid.content)}"

steps:
  - name: getPartitions
    type: action
    action: newrelic.nerdgraph.execute
    version: 1
    inputs:
      graphql: |
        query GetPartitions($accountId: Int!) {
          actor {
            account(id: $accountId) {
              logConfigurations {
                dataPartitionRules {
                  targetDataPartition
                  deleted
                }
              }
            }
          }
        }
      variables:
        accountId: "$${{ .workflowInputs.accountId }}"
      selectors:
        - name: expression
          expression: '.data.actor.account.logConfigurations.dataPartitionRules | ["Log"] + [.[] | select(.deleted == false) | .targetDataPartition] | join(", ")'

  - name: updateMacro
    type: action
    action: newrelic.nerdgraph.execute
    version: 1
    inputs:
      graphql: |
        mutation UpdateMacro($macroId: ID!, $expression: String!) {
          entityManagementUpdateNrqlMacro(
            id: $macroId
            nrqlMacroEntity: { expression: $expression }
          ) {
            entity { id expression }
          }
        }
      variables:
        macroId: "$${{ .workflowInputs.macroId }}"
        expression: "$${{ .steps.getPartitions.outputs.expression }}"
YAML

  workflow_automation_payload = jsonencode({
    query = "mutation CreateWorkflowDef($scope: WorkflowAutomationScopeInput!, $definition: WorkflowAutomationWorkflowDefinitionInput!) { workflowAutomationCreateWorkflowDefinition(scope: $scope, definition: $definition) { definition { name } } }"
    variables = {
      scope = {
        id = tostring(var.account_id)
      }
      definition = {
        yaml = base64encode(local.workflow_automation_yaml)
      }
    }
  })
}

resource "null_resource" "create_workflow_automation" {
  triggers = {
    account_id = var.account_id
    macro_id   = trimspace(data.local_file.macro_guid.content)
    yaml_hash  = sha256(local.workflow_automation_yaml)
  }

  provisioner "local-exec" {
    on_failure = continue

    command = <<-BASH
      YAML_FILE=$(mktemp /tmp/nr_workflow_yaml.XXXXXX.yaml)
      cat > "$YAML_FILE" << 'YAML'
${local.workflow_automation_yaml}
YAML

      B64=$(printf '%s' "$(cat "$YAML_FILE")" | base64 | tr -d '\n')
      rm -f "$YAML_FILE"

      # Try create first; if it already exists, fall back to update
      RESPONSE=$(curl -s -X POST "${local.nerdgraph_url}" \
        -H "Content-Type: application/json" \
        -H "Api-Key: ${var.api_key}" \
        -d "{\"query\": \"mutation { workflowAutomationCreateWorkflowDefinition(scope: {id: \\\"${var.account_id}\\\"}, definition: {yaml: \\\"$B64\\\"}) { definition { name } } }\"}")

      echo "Create response: $RESPONSE"

      if echo "$RESPONSE" | grep -q '"errors"'; then
        echo "Create failed, attempting update..."
        RESPONSE=$(curl -s -X POST "${local.nerdgraph_url}" \
          -H "Content-Type: application/json" \
          -H "Api-Key: ${var.api_key}" \
          -d "{\"query\": \"mutation { workflowAutomationUpdateWorkflowDefinition(scope: {id: \\\"${var.account_id}\\\"}, definition: {yaml: \\\"$B64\\\"}) { definition { name } } }\"}")
        echo "Update response: $RESPONSE"
      fi

      if echo "$RESPONSE" | grep -q '"errors"'; then
        echo "WARNING: Workflow Automation create and update both failed."
        exit 1
      fi

      echo "Workflow Automation definition upserted: ${local.workflow_automation_name}"
    BASH
  }

  depends_on = [data.local_file.macro_guid]
}
