# ==============================================================================
# MODULE SECURITY, GOVERNANCE & MONITORING (Cours 6 : Security, Governance & Observability)
# Implémente les exigences du Cours 6 et du cahier des charges :
# 1. Azure Key Vault + Secrets (sans mot de passe en clair dans le code)
# 2. RBAC Moindre Privilège (Key Vault Secrets User + Storage Blob/Queue/Table Data Contributor)
# 3. Azure Policy Assignment (Gouvernance : imposer les tags obligatoires ou régions approuvées)
# 4. Log Analytics Workspace + Application Insights (3 piliers : Metrics, Logs, Traces)
# 5. Action Group + 3 Règles d'alerte actionnables (HTTP 5xx, Latence, Saturation CPU)
# 6. FinOps : Budget mensuel avec alerte de consommation
# ==============================================================================

data "azurerm_client_config" "current" {}

# 1. Azure Key Vault (Cours 6 Slide 25 : Secret Manager)
resource "azurerm_key_vault" "kv" {
  name                       = "kv-${var.project_name}-${var.environment}"
  location                   = var.location
  resource_group_name        = var.resource_group_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  enable_rbac_authorization  = true
  tags                       = var.tags
}

# RBAC : L'utilisateur/pipeline Terraform qui déploie a le droit d'écrire les secrets
resource "azurerm_role_assignment" "deployer_kv_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# RBAC Moindre Privilège (Cours 6 Slide 20-21 & 27) :
# La Managed Identity de l'application ne peut QUE lire les secrets (pas les modifier/supprimer)
resource "azurerm_role_assignment" "app_kv_secrets_user" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.managed_identity_principal_id
}

# RBAC Moindre Privilège sur le Storage Account (Blobs, Queues, Tables)
resource "azurerm_role_assignment" "app_storage_blob" {
  scope                = var.storage_account_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

resource "azurerm_role_assignment" "app_storage_queue" {
  scope                = var.storage_account_id
  role_definition_name = "Storage Queue Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

resource "azurerm_role_assignment" "app_storage_table" {
  scope                = var.storage_account_id
  role_definition_name = "Storage Table Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

# Secrets stockés dans Key Vault
resource "azurerm_key_vault_secret" "db_password" {
  name         = "db-admin-password"
  value        = var.db_admin_password
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [azurerm_role_assignment.deployer_kv_officer]
}

resource "azurerm_key_vault_secret" "storage_conn" {
  name         = "azure-storage-connection-string"
  value        = var.storage_connection_string
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [azurerm_role_assignment.deployer_kv_officer]
}

resource "azurerm_key_vault_secret" "gemini_key" {
  count        = var.gemini_api_key != "" ? 1 : 0
  name         = "gemini-api-key"
  value        = var.gemini_api_key
  key_vault_id = azurerm_key_vault.kv.id
  depends_on   = [azurerm_role_assignment.deployer_kv_officer]
}

# 2. Gouvernance : Policy as Code (Cours 6 Slide 37-39)
# Built-in Azure Policy "Require a tag on resources" (871b6d14-10aa-478d-b590-94f262ecfa99)
# Impose le tag obligatoire `owner` sur le Resource Group
data "azurerm_policy_definition" "require_tag" {
  display_name = "Require a tag on resources"
}

resource "azurerm_resource_group_policy_assignment" "require_owner_tag" {
  name                 = "require-owner-tag-${var.environment}"
  resource_group_id    = var.resource_group_id
  policy_definition_id = data.azurerm_policy_definition.require_tag.id
  display_name         = "Gouvernance : Tag obligatoire 'owner'"
  enforce              = true

  parameters = jsonencode({
    tagName = {
      value = "owner"
    }
  })
}

# 3. Observabilité (Cours 6 Slide 49-51 : Metrics, Logs, Distributed Traces)
resource "azurerm_log_analytics_workspace" "logs" {
  name                = "law-${var.project_name}-${var.environment}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_application_insights" "appinsights" {
  name                = "appi-${var.project_name}-${var.environment}"
  location            = var.location
  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.logs.id
  application_type    = "web"
  tags                = var.tags
}

# 4. Actionable Alerts & Action Group (Cours 6 Slide 56-57)
resource "azurerm_monitor_action_group" "ops_alerts" {
  name                = "ag-${var.project_name}-${var.environment}"
  resource_group_name = var.resource_group_name
  short_name          = "fastapplyag"
  tags                = var.tags

  email_receiver {
    name                    = "student-owner-email"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}

# Alerte 1 : Taux d'erreurs HTTP 5xx (Reliability / Error Budget - Cours 6 Slide 52-54)
resource "azurerm_monitor_metric_alert" "http_5xx_alert" {
  name                = "alert-${var.project_name}-http5xx"
  resource_group_name = var.resource_group_name
  scopes              = [var.backend_app_id]
  description         = "Alerte si l'API FastApply renvoie plus de 5 erreurs HTTP 5xx en 5 minutes."
  severity            = 1
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Web/sites"
    metric_name      = "Http5xx"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = 5
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops_alerts.id
  }
}

# Alerte 2 : Latence élevée (Golden Signal: Latency - Cours 6 Slide 52)
resource "azurerm_monitor_metric_alert" "high_latency_alert" {
  name                = "alert-${var.project_name}-latency"
  resource_group_name = var.resource_group_name
  scopes              = [var.backend_app_id]
  description         = "Alerte si le temps de réponse moyen dépasse 3 secondes sur 5 minutes."
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Web/sites"
    metric_name      = "AverageResponseTime"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 3
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops_alerts.id
  }
}

# Alerte 3 : Saturation CPU sur l'App Service Plan (Golden Signal: Saturation - Cours 6 Slide 52)
resource "azurerm_monitor_metric_alert" "cpu_saturation_alert" {
  name                = "alert-${var.project_name}-cpu-high"
  resource_group_name = var.resource_group_name
  scopes              = [var.app_service_plan_id]
  description         = "Alerte si l'utilisation CPU moyenne de l'App Service Plan dépasse 80%."
  severity            = 2
  frequency           = "PT1M"
  window_size         = "PT5M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.Web/serverfarms"
    metric_name      = "CpuPercentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 80
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops_alerts.id
  }
}

# 5. FinOps : Budget mensuel sur le Resource Group (Cours 6 Slide 41-43)
resource "azurerm_consumption_budget_resource_group" "finops_budget" {
  name              = "budget-${var.project_name}-${var.environment}"
  resource_group_id = var.resource_group_id
  amount            = 25
  time_grain        = "Monthly"

  time_period {
    start_date = "2026-12-01T00:00:00Z"
    end_date   = "2027-06-01T00:00:00Z"
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
  }
}
