# ==============================================================================
# COURS 5 (Slide 56) : Outputs Terraform avec `sensitive = true` et `depends_on`
# Expose les URLs et informations clés à la fin de `terraform apply`.
# ==============================================================================

output "resource_group_name" {
  description = "Nom du Resource Group Azure"
  value       = azurerm_resource_group.main.name
}

output "frontend_public_url" {
  description = "URL publique du Frontend Streamlit (Web Tier)"
  value       = module.compute.frontend_url
}

output "backend_internal_url" {
  description = "URL interne de l'API FastAPI (Application Tier)"
  value       = module.compute.backend_url
}

output "cdn_endpoint_hostname" {
  description = "Hostname du CDN Azure (Cours 4 Slide 67 - Edge Caching)"
  value       = module.network.cdn_endpoint_hostname
}

output "load_balancer_public_ip" {
  description = "Adresse IP publique du Load Balancer Azure (Cours 4 Slide 52)"
  value       = module.network.load_balancer_public_ip
}

output "storage_account_primary_blob_endpoint" {
  description = "Endpoint Azure Blob Storage pour les PDF générés (Cours 2 Slide 27)"
  value       = module.database.storage_blob_endpoint
}

# Exemple exact inspiré du Cours 5 (Slide 56) avec `sensitive = true` et `depends_on`
output "database_connection_string" {
  description = "Chaîne de connexion PostgreSQL complète (masquée dans la console)"
  value       = module.database.database_url
  sensitive   = true
  depends_on  = [module.database]
}

output "storage_connection_string" {
  description = "Chaîne de connexion Azure Storage Account (Blobs, Files, Queues, Tables)"
  value       = module.database.storage_connection_string
  sensitive   = true
  depends_on  = [module.database]
}

output "key_vault_uri" {
  description = "URI du coffre-fort Azure Key Vault (Cours 6)"
  value       = module.security_monitoring.key_vault_uri
}

output "managed_identity_id" {
  description = "ID de la Managed Identity de l'application (Cours 6)"
  value       = azurerm_user_assigned_identity.app_identity.id
}

output "log_analytics_workspace_id" {
  description = "ID du Log Analytics Workspace Azure Monitor (Cours 6)"
  value       = module.security_monitoring.log_analytics_workspace_id
}

