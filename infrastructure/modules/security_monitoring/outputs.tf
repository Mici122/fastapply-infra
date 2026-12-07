output "key_vault_uri" {
  description = "URI du Azure Key Vault"
  value       = azurerm_key_vault.kv.vault_uri
}

output "log_analytics_workspace_id" {
  description = "ID du Log Analytics Workspace"
  value       = azurerm_log_analytics_workspace.logs.id
}

output "application_insights_connection_string" {
  description = "Connection string Application Insights"
  value       = azurerm_application_insights.appinsights.connection_string
  sensitive   = true
}
