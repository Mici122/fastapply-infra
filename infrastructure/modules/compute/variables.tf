variable "project_name" { type = string }
variable "environment" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "tags" { type = map(string) }
variable "managed_identity_id" { type = string }
variable "front_subnet_id" { type = string }
variable "back_subnet_id" { type = string }
variable "database_url" {
  type      = string
  sensitive = true
}
variable "storage_account_name" { type = string }
variable "storage_primary_access_key" {
  type      = string
  sensitive = true
}
variable "storage_connection_string" {
  type      = string
  sensitive = true
}
variable "gemini_api_key" {
  type      = string
  sensitive = true
}
variable "vm_size" { type = string }
variable "ssh_public_key" { type = string }
variable "enable_vm" {
  type    = bool
  default = true
}

output "frontend_url" {
  value = "https://${azurerm_linux_web_app.frontend_ui.default_hostname}"
}

output "backend_url" {
  value = "https://${azurerm_linux_web_app.backend_api.default_hostname}"
}

output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}

output "backend_app_id" {
  value = azurerm_linux_web_app.backend_api.id
}

output "frontend_app_id" {
  value = azurerm_linux_web_app.frontend_ui.id
}

output "app_service_plan_id" {
  value = azurerm_service_plan.app_plan.id
}

