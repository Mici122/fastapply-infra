variable "project_name" {
  type = string
}

variable "environment" {
  type = string
}

variable "location" {
  type = string
}

variable "resource_group_id" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "tags" {
  type = map(string)
}

variable "alert_email" {
  type    = string
  default = "micipssa.djaroun@student.junia.com"
}

variable "storage_account_id" {
  type = string
}

variable "storage_connection_string" {
  type      = string
  sensitive = true
}

variable "db_admin_password" {
  type      = string
  sensitive = true
}

variable "gemini_api_key" {
  type      = string
  sensitive = true
  default   = ""
}

variable "backend_app_id" {
  type = string
}

variable "frontend_app_id" {
  type = string
}

variable "app_service_plan_id" {
  type = string
}

variable "managed_identity_principal_id" {
  type = string
}
