# ==============================================================================
# Interrupteurs de coût (abonnement Azure for Students : 100 $ de crédits)
# Permettent d'activer les ressources les plus chères uniquement pour la démo.
#   terraform apply -var="enable_cdn=true"
#   terraform apply -var="enable_vm=false"
# ==============================================================================

variable "enable_cdn" {
  description = "Déployer Azure Front Door (CDN, Cours 4). ~35 $/mois de frais fixes."
  type        = bool
  default     = false
}

variable "enable_vm" {
  description = "Déployer la VM Linux IaaS (Cours 3). Désactivée par défaut : les tailles B2s et B2ts_v2 sont refusées en France Central pour l'abonnement Azure for Students (SkuNotAvailable)."
  type        = bool
  default     = false
}

variable "enable_postgres" {
  description = "Déployer Azure Database for PostgreSQL Flexible Server. Désactivé par défaut si la région Student renvoie SkuNotAvailable (l'application bascule alors sur SQLite + Azure Storage Blobs/Tables/Queues)."
  type        = bool
  default     = false
}

