terraform {
  required_version = ">= 1.3.0"

  required_providers {
    newrelic = {
      source  = "newrelic/newrelic"
      version = "~> 3.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.0"
    }
  }
}

provider "newrelic" {
  account_id = var.account_id
  # api_key and region are read from NEW_RELIC_API_KEY and NEW_RELIC_REGION env vars automatically.
  # Do not pass var.api_key here — it is only used for the webhook auth_header in workflow.tf.
}
