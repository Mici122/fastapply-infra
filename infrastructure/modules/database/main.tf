# ==============================================================================
# MODULE DATABASE & STORAGE (Cours 2 : Storage on the Cloud)
# Implémente tous les services de stockage vus dans le Cours 2 :
# 1. Base relationnelle managée : Azure Database for PostgreSQL Flexible Server
# 2. Azure Storage Account (avec réplication LRS/ZRS/GRS/GZRS configurable) :
#    - Azure Blobs (stockage objet des CV et Lettres PDF générés)
#    - Azure Files (partage SMB/NFS pour les templates Typst partagés)
#    - Azure Queues (file de messages asynchrones < 64 KB lors de chaque génération)
#    - Azure Tables (stockage NoSQL clé-valeur PartitionKey/RowKey pour l'audit)
# 3. Lifecycle Management Policy (Hot -> Cool 30j -> Cold 90j -> Archive 180j -> Delete 365j)
# ==============================================================================

# 1. Azure Storage Account (Cours 2 Slide 25)
resource "azurerm_storage_account" "storage" {
  name                     = "st${replace(var.project_name, "-", "")}${var.environment}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = var.storage_replication_type # ZRS par défaut (Cours 2 Slide 56)
  access_tier              = "Hot"                        # Cours 2 Slide 62
  min_tls_version          = "TLS1_2"
  tags                     = var.tags
}

# --- Service 1 : Azure Blobs (Cours 2 Slide 27-32 : Object Storage pour les PDF) ---
resource "azurerm_storage_container" "pdfs_blob" {
  name                  = "candidatures-pdfs"
  storage_account_name  = azurerm_storage_account.storage.name
  container_access_type = "private"
}

# --- Service 2 : Azure Files (Cours 2 Slide 33-37 : File Storage partagé SMB/NFS) ---
resource "azurerm_storage_share" "templates_share" {
  name                 = "typst-templates-share"
  storage_account_name = azurerm_storage_account.storage.name
  quota                = 5 # 5 Go
}

# --- Service 3 : Azure Queues (Cours 2 Slide 38-44 : Messages asynchrones jusqu'à 64 KB) ---
resource "azurerm_storage_queue" "pdf_events_queue" {
  name                 = "pdf-generation-events"
  storage_account_name = azurerm_storage_account.storage.name
}

# --- Service 4 : Azure Tables (Cours 2 Slide 45-49 : NoSQL Key-Value PartitionKey/RowKey) ---
resource "azurerm_storage_table" "audit_table" {
  name                 = "candidaturesaudit"
  storage_account_name = azurerm_storage_account.storage.name
}

# --- Data Lifecycle Management (Cours 2 Slide 60-68 : Hot -> Cool -> Cold -> Archive -> Delete) ---
resource "azurerm_storage_management_policy" "lifecycle" {
  storage_account_id = azurerm_storage_account.storage.id

  rule {
    name    = "pdf-candidatures-lifecycle-rule"
    enabled = true

    filters {
      prefix_match = ["candidatures-pdfs/"]
      blob_types   = ["blockBlob"]
    }

    actions {
      base_blob {
        # Cours 2 Slide 63-67 : Transition automatique selon l'âge du fichier
        tier_to_cool_after_days_since_modification_greater_than    = 30
        tier_to_cold_after_days_since_modification_greater_than    = 90
        tier_to_archive_after_days_since_modification_greater_than = 180
        delete_after_days_since_modification_greater_than          = 365
      }
    }
  }
}

# 2. Base de données relationnelle : Azure PostgreSQL Flexible Server (Data Tier isolé)
resource "azurerm_private_dns_zone" "postgres_dns" {
  name                = "${var.project_name}.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgres_dns_link" {
  name                  = "postgres-vnet-link"
  private_dns_zone_name = azurerm_private_dns_zone.postgres_dns.name
  virtual_network_id    = var.vnet_id
  resource_group_name   = var.resource_group_name
  tags                  = var.tags
}

resource "azurerm_postgresql_flexible_server" "postgres" {
  count                         = var.enable_postgres ? 1 : 0
  name                          = "psql-${var.project_name}-${var.environment}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = "16"
  delegated_subnet_id           = var.data_subnet_id
  private_dns_zone_id           = azurerm_private_dns_zone.postgres_dns.id
  public_network_access_enabled = false
  administrator_login           = var.db_admin_username
  administrator_password        = var.db_admin_password
  zone                          = "1"
  storage_mb                    = 32768
  sku_name                      = "B_Standard_B1ms"
  tags                          = var.tags

  depends_on = [azurerm_private_dns_zone_virtual_network_link.postgres_dns_link]
}

resource "azurerm_postgresql_flexible_server_database" "career_db" {
  count     = var.enable_postgres ? 1 : 0
  name      = "career_db"
  server_id = azurerm_postgresql_flexible_server.postgres[0].id
  collation = "en_US.utf8"
  charset   = "utf8"
}

