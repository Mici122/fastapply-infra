# ==============================================================================
# COURS 5 (Slide 56) : Variables d'entrée Terraform (Input Variables)
# Permettent de paramétrer l'infrastructure (dev, staging, prod) sans code en dur.
# ==============================================================================

variable "project_name" {
  description = "Nom du projet Cloud"
  type        = string
  default     = "fastapply"
}

variable "owner" {
  description = "Propriétaire / équipe responsable des ressources (Tag obligatoire Cours 6)"
  type        = string
  default     = "micipssa-djaroun"
}

variable "alert_email" {
  description = "Adresse e-mail recevant les alertes Azure Monitor & FinOps (Cours 6)"
  type        = string
  default     = "micipssa.djaroun@student.junia.com"
}

variable "environment" {
  description = "Environnement de déploiement (dev, staging, prod)"
  type        = string
  default     = "prod"
}

variable "location" {
  description = "Région Azure (Cours 1 - Data sovereignty & Latency, ex: France Central)"
  type        = string
  default     = "francecentral"
}

# --- Réseau (Cours 4 - Slide 33 & 71 : Architecture 3-tiers) ---
variable "vnet_address_space" {
  description = "Plage CIDR du Virtual Network (VNet)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "front_subnet_prefix" {
  description = "Sous-réseau Front/Web Tier (Cours 4 Slide 71 : 10.0.3.0/24)"
  type        = string
  default     = "10.0.3.0/24"
}

variable "back_subnet_prefix" {
  description = "Sous-réseau Back/Application Tier (Cours 4 Slide 71 : 10.0.1.0/24)"
  type        = string
  default     = "10.0.1.0/24"
}

variable "data_subnet_prefix" {
  description = "Sous-réseau Data Tier isolé (Cours 4 Slide 71 : 10.0.2.0/24)"
  type        = string
  default     = "10.0.2.0/24"
}

# --- Stockage & Base de données (Cours 2) ---
variable "storage_replication_type" {
  description = "Type de réplication Azure Storage (Cours 2 Slide 54-59 : LRS supporte le tier Archive)"
  type        = string
  default     = "LRS"
}

variable "db_admin_username" {
  description = "Utilisateur administrateur PostgreSQL"
  type        = string
  default     = "cvadmin"
}

variable "db_admin_password" {
  description = "Mot de passe administrateur PostgreSQL (optionnel : généré automatiquement via random_password et stocké dans Key Vault)"
  type        = string
  sensitive   = true
  default     = ""
}

# --- Compute & IA (Cours 3 & 12-Factor Config) ---
variable "gemini_api_key" {
  description = "Clé API Gemini injectée par variable d'environnement (Cours 5 - 12-Factor III)"
  type        = string
  sensitive   = true
  default     = ""
}

variable "vm_size" {
  description = "Taille de la VM IaaS (Cours 3 Slide 23 : Série B Burstable v2 compatible FranceCentral)"
  type        = string
  default     = "Standard_B2ts_v2"
}

variable "ssh_public_key" {
  description = "Clé publique SSH pour l'administration sécurisée de la VM (Cours 3 Slide 33)"
  type        = string
  default     = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQCp1bZPHuuTg16pmfr1PUdt+iEzWezRu9eDUAIZM+8RO1U2lUURgVVXxbUjvpF/klWB2mb92dDB7At1wxywj4t5AVRlxIdna0EVbqnB0+A57CtJ1NKGYG1WT/L/YvE0CNzdlWW0VLn+qjCwwJxVPYzVfHfCKySotIRxKoVH1y4VbWVwyg26WFm5L2d6OiHYB+4yjQab2Tm9ffDEOaDcLSwJX/URROp4kLswNS+uA1S+WM/W0ltY9PE38AuWifj4YE176qdbz+9kucC2wwuMN+Ax0uBzU07Mb8tmYBBD5ZU9nAKoQ3gJik/OYVKmWnLRFFwfjJHQhLQhiLbGL2l68UCR student@junia.com"
}

