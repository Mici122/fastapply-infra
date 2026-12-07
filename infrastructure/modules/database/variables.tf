variable "project_name" { type = string }
variable "environment" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "tags" { type = map(string) }
variable "data_subnet_id" { type = string }
variable "vnet_id" { type = string }
variable "db_admin_username" { type = string }
variable "db_admin_password" {
  type      = string
  sensitive = true
}
variable "storage_replication_type" { type = string }
variable "enable_postgres" {
  type    = bool
  default = false
}

output "database_url" {
  value     = var.enable_postgres ? "postgresql://${var.db_admin_username}:${var.db_admin_password}@${azurerm_postgresql_flexible_server.postgres[0].fqdn}:5432/${azurerm_postgresql_flexible_server_database.career_db[0].name}" : ""
  sensitive = true
}

output "storage_account_name" {
  value = azurerm_storage_account.storage.name
}

output "storage_account_id" {
  value = azurerm_storage_account.storage.id
}

output "storage_primary_access_key" {
  value     = azurerm_storage_account.storage.primary_access_key
  sensitive = true
}

output "storage_connection_string" {
  value     = azurerm_storage_account.storage.primary_connection_string
  sensitive = true
}

output "storage_blob_endpoint" {
  value = azurerm_storage_account.storage.primary_blob_endpoint
}

