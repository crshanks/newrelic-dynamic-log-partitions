variable "account_id" {
  description = "Your New Relic Account ID."
  type        = number
}

variable "api_key" {
  description = "Your New Relic User API Key (NRAK-...). Used to authenticate the UpdateMacro webhook header. Set via TF_VAR_api_key (same value as NEW_RELIC_API_KEY)."
  type        = string
  sensitive   = true
}

variable "region" {
  description = "New Relic region: US or EU. Note: NRQL Macros are region-specific."
  type        = string
  default     = "US"

  validation {
    condition     = contains(["US", "EU"], var.region)
    error_message = "Region must be either 'US' or 'EU'."
  }
}

variable "org_id" {
  description = "Your New Relic Organization ID. Required for scoping the NRQL Macro to the organization."
  type        = string
}

variable "macro_name" {
  description = "The name of the NRQL Macro used as the dynamic FROM clause alias."
  type        = string
  default     = "demoLogPartitions"
}

variable "macro_expression" {
  description = "Comma-separated list of log partition names the macro expands to. Add new partitions here as they are provisioned."
  type        = string
  default     = "Log"
}
