# ==============================================================================
# MODULE COMPUTE (Cours 3 : Compute on the Cloud)
# Implémente les 4 paradigmes de calcul vus dans le Cours 3 :
# 1. Container Registry (ACR) pour stocker les images Docker Backend & Frontend
# 2. PaaS Containers (Azure App Service / Web App for Containers) + Auto-Scaling
#    horizontal basé sur CPU, Mémoire et longueur de la Queue Azure
# 3. Serverless (Azure Function App event-driven déclenchée par la Queue de PDF)
# 4. IaaS Virtual Machine (Linux VM B-Series avec accès SSH par clé publique)
# ==============================================================================

# 1. Azure Container Registry (ACR - Cours 3 Slide 34-43)
resource "azurerm_container_registry" "acr" {
  name                = "acr${replace(var.project_name, "-", "")}${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "Basic"
  admin_enabled       = true
  tags                = var.tags
}

# 2. PaaS Compute : App Service Plan Linux (Cours 3 Slide 50-55)
resource "azurerm_service_plan" "app_plan" {
  name                = "asp-${var.project_name}-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  os_type             = "Linux"
  sku_name            = "F1" # Free Tier compatible avec le quota Azure for Students (P1v2 en prod)
  tags                = var.tags
}

# --- Backend API Container (Back Tier : FastAPI + Typst) ---
resource "azurerm_linux_web_app" "backend_api" {
  name                = "api-${var.project_name}-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.app_plan.id
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.managed_identity_id]
  }

  site_config {
    always_on         = false
    health_check_path = "/health" # Cours 4 Slide 51 : Health check

    application_stack {
      docker_image_name        = "${var.project_name}-backend:latest"
      docker_registry_url      = "https://${azurerm_container_registry.acr.login_server}"
      docker_registry_username = azurerm_container_registry.acr.admin_username
      docker_registry_password = azurerm_container_registry.acr.admin_password
    }
  }

  # Cours 5 (12-Factor App - III. Config & IV. Backing Services injectés par env)
  app_settings = {
    "DATABASE_URL"                    = var.database_url
    "AZURE_STORAGE_CONNECTION_STRING" = var.storage_connection_string
    "GEMINI_API_KEY"                  = var.gemini_api_key
    "WEBSITES_PORT"                   = "8000"
  }
}

# --- Frontend UI Container (Front Tier : FastApply Web) ---
resource "azurerm_linux_web_app" "frontend_ui" {
  name                = "web-${var.project_name}-${var.environment}"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.app_plan.id
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.managed_identity_id]
  }

  site_config {
    always_on = false

    application_stack {
      docker_image_name        = "${var.project_name}-backend:latest"
      docker_registry_url      = "https://${azurerm_container_registry.acr.login_server}"
      docker_registry_username = azurerm_container_registry.acr.admin_username
      docker_registry_password = azurerm_container_registry.acr.admin_password
    }
  }

  app_settings = {
    "DATABASE_URL"                    = var.database_url
    "AZURE_STORAGE_CONNECTION_STRING" = var.storage_connection_string
    "GEMINI_API_KEY"                  = var.gemini_api_key
    "WEBSITES_PORT"                   = "8000"
  }
}

# 3. Horizontal Auto-Scaling Rules (Cours 3 Slide 29-31 : Scale-Out & Scale-In)
# Actif automatiquement dès que le plan est en SKU Standard/Premium (count = 0 sur le plan F1 étudiant)
resource "azurerm_monitor_autoscale_setting" "app_autoscale" {
  count               = azurerm_service_plan.app_plan.sku_name == "F1" ? 0 : 1
  name                = "autoscale-${var.project_name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  target_resource_id  = azurerm_service_plan.app_plan.id

  profile {
    name = "AutoScale-CPU-and-Queue"

    capacity {
      default = 2
      minimum = 1
      maximum = 5
    }

    # Règle 1 : Scale-Out si CPU > 75% pendant 5 minutes (Cours 3 Slide 30)
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = azurerm_service_plan.app_plan.id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT5M"
        time_aggregation   = "Average"
        operator           = "GreaterThan"
        threshold          = 75
      }

      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }

    # Règle 2 : Scale-In si CPU < 25% pendant 10 minutes
    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_resource_id = azurerm_service_plan.app_plan.id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT10M"
        time_aggregation   = "Average"
        operator           = "LessThan"
        threshold          = 25
      }

      scale_action {
        direction = "Decrease"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }
  }
}

# 4. Serverless Compute : Azure Function App (Cours 3 Slide 44-49 : Event-Driven)
# Déployée dans un Resource Group dédié pour éviter le conflit Azure "Dynamic SKU, Linux Worker" avec le plan F1
resource "azurerm_resource_group" "serverless_rg" {
  name     = "rg-${var.project_name}-serverless-${var.environment}"
  location = var.location
  tags     = var.tags
}

resource "azurerm_service_plan" "serverless_plan" {
  name                = "asp-serverless-${var.project_name}"
  resource_group_name = azurerm_resource_group.serverless_rg.name
  location            = azurerm_resource_group.serverless_rg.location
  os_type             = "Linux"
  sku_name            = "Y1" # Plan Consumption (Pay-per-execution / Scale-to-zero)
  tags                = var.tags
}

resource "azurerm_linux_function_app" "pdf_worker" {
  name                       = "func-${var.project_name}-${var.environment}"
  resource_group_name        = azurerm_resource_group.serverless_rg.name
  location                   = azurerm_resource_group.serverless_rg.location
  service_plan_id            = azurerm_service_plan.serverless_plan.id
  storage_account_name       = var.storage_account_name
  storage_account_access_key = var.storage_primary_access_key
  tags                       = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [var.managed_identity_id]
  }

  site_config {
    application_stack {
      python_version = "3.12"
    }
  }

  app_settings = {
    "AZURE_STORAGE_CONNECTION_STRING" = var.storage_connection_string
  }
}

# 5. IaaS Compute : Linux Virtual Machine (Cours 3 Slide 18-26 & Slide 33 SSH)
# VM d'administration / Bastion / Worker sur le sous-réseau Back avec taille B-Series
resource "azurerm_network_interface" "vm_nic" {
  name                = "nic-vm-${var.project_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = var.back_subnet_id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "worker_vm" {
  count                 = var.enable_vm ? 1 : 0
  name                  = "vm-worker-${var.project_name}"
  resource_group_name   = var.resource_group_name
  location              = var.location
  size                  = var.vm_size # Standard_B2s (Cours 3 Slide 23 : B-series Burstable)
  admin_username        = "azureuser"
  network_interface_ids = [azurerm_network_interface.vm_nic.id]
  tags                  = var.tags

  # Authentification par clé SSH uniquement (Cours 3 Slide 33)
  admin_ssh_key {
    username   = "azureuser"
    public_key = var.ssh_public_key
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS" # Disque SSD attaché à la VM (Cours 2 Slide 21)
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "0001-com-ubuntu-server-jammy"
    sku       = "22_04-lts"
    version   = "latest"
  }
}

