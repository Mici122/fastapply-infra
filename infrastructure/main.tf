# ==============================================================================
# COURS 5 (Cloud-Native Engineering) : Infrastructure as Code (Terraform)
# Architecture modulaire exacte du Cours 5 (Slide 58) déployant l'architecture
# 3-tiers complète vue dans les Cours 1, 2, 3, 4 et 5 sur Microsoft Azure.
# ==============================================================================

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Cours 5 (Slide 55) : Remote State dans Azure Blob Storage
  # (Commenté par défaut pour permettre `terraform init -backend=false` en local/CI sans compte Azure actif)
  # backend "azurerm" {
  #   resource_group_name  = "rg-terraform-state"
  #   storage_account_name = "stcloudcareerstate"
  #   container_name       = "tfstate"
  #   key                  = "prod.terraform.tfstate"
  # }
}

provider "azurerm" {
  features {}
  skip_provider_registration = true
}

locals {
  # Gouvernance (Cours 6 Slide 33-34 & Cahier des charges) : Tags obligatoires sur chaque ressource
  common_tags = {
    owner       = var.owner
    project     = var.project_name
    environment = var.environment
    course      = "JUNIA-Cloud-Computing"
    managed_by  = "Terraform"
  }
  effective_db_password = var.db_admin_password != "" ? var.db_admin_password : random_password.db_password.result
}

# Génération sécurisée du mot de passe BDD (aucun secret en dur dans Git - Malus évité)
resource "random_password" "db_password" {
  length           = 20
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

# ------------------------------------------------------------------------------
# COURS 1 : Resource Group (Conteneur logique pour toutes les ressources du projet)
# ------------------------------------------------------------------------------
resource "azurerm_resource_group" "main" {
  name     = "rg-${var.project_name}-${var.environment}"
  location = var.location
  tags     = local.common_tags
}

# ------------------------------------------------------------------------------
# COURS 6 : Managed Identity (Identité managée sans mot de passe applicatif)
# ------------------------------------------------------------------------------
resource "azurerm_user_assigned_identity" "app_identity" {
  name                = "id-${var.project_name}-${var.environment}"
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  tags                = local.common_tags
}

# ------------------------------------------------------------------------------
# MODULE 1 : NETWORK (Cours 4 - VNet, 3 Subnets, NSGs, Route Table, NAT Gateway,
#            Load Balancer, DNS Zone, CDN)
# ------------------------------------------------------------------------------
module "network" {
  source              = "./modules/network"
  project_name        = var.project_name
  environment         = var.environment
  location            = azurerm_resource_group.main.location
  resource_group_name = azurerm_resource_group.main.name
  vnet_address_space  = var.vnet_address_space
  front_subnet_prefix = var.front_subnet_prefix
  back_subnet_prefix  = var.back_subnet_prefix
  data_subnet_prefix  = var.data_subnet_prefix
  enable_cdn          = var.enable_cdn
  tags                = local.common_tags
}

# ------------------------------------------------------------------------------
# MODULE 2 : DATABASE & STORAGE (Cours 2 & 4 - PostgreSQL Flexible Server +
#            Azure Storage Account : Blobs, Files, Queues, Tables + Lifecycle)
# ------------------------------------------------------------------------------
module "database" {
  source                   = "./modules/database"
  project_name             = var.project_name
  environment              = var.environment
  location                 = azurerm_resource_group.main.location
  resource_group_name      = azurerm_resource_group.main.name
  tags                     = local.common_tags
  data_subnet_id           = module.network.data_subnet_id
  vnet_id                  = module.network.vnet_id
  db_admin_username        = var.db_admin_username
  db_admin_password        = local.effective_db_password
  storage_replication_type = var.storage_replication_type
  enable_postgres          = var.enable_postgres
}

# ------------------------------------------------------------------------------
# MODULE 3 : COMPUTE (Cours 3 - ACR, Containers PaaS, Auto-Scaling, VM IaaS,
#            Serverless Azure Function)
# ------------------------------------------------------------------------------
module "compute" {
  source                     = "./modules/compute"
  project_name               = var.project_name
  environment                = var.environment
  location                   = azurerm_resource_group.main.location
  resource_group_name        = azurerm_resource_group.main.name
  tags                       = local.common_tags
  managed_identity_id        = azurerm_user_assigned_identity.app_identity.id
  front_subnet_id            = module.network.front_subnet_id
  back_subnet_id             = module.network.back_subnet_id
  database_url               = module.database.database_url
  storage_account_name       = module.database.storage_account_name
  storage_primary_access_key = module.database.storage_primary_access_key
  storage_connection_string  = module.database.storage_connection_string
  gemini_api_key             = var.gemini_api_key
  vm_size                    = var.vm_size
  ssh_public_key             = var.ssh_public_key
  enable_vm                  = var.enable_vm
}

# ------------------------------------------------------------------------------
# MODULE 4 : SECURITY, GOVERNANCE & MONITORING (Cours 6 - Key Vault, RBAC,
#            Policy Assignment, Log Analytics, App Insights, Alertes, FinOps)
# ------------------------------------------------------------------------------
module "security_monitoring" {
  source                        = "./modules/security_monitoring"
  project_name                  = var.project_name
  environment                   = var.environment
  location                      = azurerm_resource_group.main.location
  resource_group_id             = azurerm_resource_group.main.id
  resource_group_name           = azurerm_resource_group.main.name
  tags                          = local.common_tags
  alert_email                   = var.alert_email
  storage_account_id            = module.database.storage_account_id
  storage_connection_string     = module.database.storage_connection_string
  db_admin_password             = local.effective_db_password
  gemini_api_key                = var.gemini_api_key
  backend_app_id                = module.compute.backend_app_id
  frontend_app_id               = module.compute.frontend_app_id
  app_service_plan_id           = module.compute.app_service_plan_id
  managed_identity_principal_id = azurerm_user_assigned_identity.app_identity.principal_id
}

