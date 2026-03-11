# ---------------------------------------------------------------------------
# NRQL Macro — created via NerdGraph because the Limited Preview feature
# does not yet have a native Terraform resource (as of provider v3).
#
# IMPORTANT: NRQL Macros are currently in Limited Preview.
# - They must be created via API (NerdGraph), not the UI.
# - Macros are region-specific; ensure NEW_RELIC_REGION matches your account.
# - Parameterized macros must also be managed via API during the preview.
#
# Implementation: null_resource + local-exec curl, because newrelic_nerdgraph_graphql
# does not exist in the newrelic/newrelic provider v3.
# ---------------------------------------------------------------------------

locals {
  nerdgraph_url = var.region == "EU" ? "https://api.eu.newrelic.com/graphql" : "https://api.newrelic.com/graphql"

  create_macro_payload = jsonencode({
    query = "mutation CreateMacro($name: String!, $expression: String!, $numParameters: Int, $orgId: ID!) { entityManagementCreateNrqlMacro(nrqlMacroEntity: {expression: $expression, name: $name, numParameters: $numParameters, scope: {type: ORGANIZATION, id: $orgId}}) { entity { id name expression } } }"
    variables = {
      name          = var.macro_name
      expression    = var.macro_expression
      numParameters = null
      orgId         = var.org_id
    }
  })
}

resource "null_resource" "create_macro" {
  triggers = {
    macro_name       = var.macro_name
    macro_expression = var.macro_expression
    org_id           = var.org_id
    region           = var.region
  }

  provisioner "local-exec" {
    # on_failure = continue so the dashboard and workflow resources are not
    # rolled back while waiting for the Limited Preview to be enabled on this org.
    on_failure = continue

    # Write the payload to a temp file to avoid shell quoting conflicts.
    # NOTE: If apply fails silently, check whether a macro with this name already
    # exists in the org — the API does not allow duplicate names. Delete the
    # existing macro first, then re-run: terraform apply -replace=null_resource.create_macro
    command = <<-BASH
      PAYLOAD_FILE=$(mktemp /tmp/nr_macro_payload.XXXXXX.json)
      cat > "$PAYLOAD_FILE" << 'PAYLOAD'
${local.create_macro_payload}
PAYLOAD

      RESPONSE=$(curl -s -X POST "${local.nerdgraph_url}" \
        -H "Content-Type: application/json" \
        -H "Api-Key: ${var.api_key}" \
        -d @"$PAYLOAD_FILE")

      rm -f "$PAYLOAD_FILE"
      echo "NerdGraph response: $RESPONSE"

      if echo "$RESPONSE" | grep -q '"errors"'; then
        echo "WARNING: NerdGraph mutation failed — check the response above."
        echo "Once resolved, re-run: terraform apply -replace=null_resource.create_macro"
        exit 1
      fi

      echo "Macro created successfully."
      MACRO_ID=$(echo "$RESPONSE" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['entityManagementCreateNrqlMacro']['entity']['id'])")
      echo "$MACRO_ID" > "${path.module}/macro_guid.txt"
      echo "Macro GUID: $MACRO_ID"
    BASH
  }
}

data "local_file" "macro_guid" {
  filename   = "${path.module}/macro_guid.txt"
  depends_on = [null_resource.create_macro]
}
