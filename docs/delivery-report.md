# Rapport de Rendu — FastApply. (Cloud Computing)

**Auteurs :** Micipssa Djaroun, Fodé Lamine DIAKHABY, Mike LOMBAMBA YENGE, Ayoub TAZI CHIBI — JUNIA ISEN  
**Module :** Cloud Computing (Cours 1 à 7) — Enseignant : Maximilien Walbecq  
**Date :** 7 décembre 2026  

---

## 1. Contexte et objectifs

**FastApply.** est une plateforme Cloud-Native permettant à un candidat d'automatiser et de piloter sa recherche de stage ou d'emploi. À partir du texte brut d'une offre d'emploi, l'application :
1. Adapte le profil réel du candidat via un modèle d'IA générative (**Gemini**, avec un mode de repli déterministe embarqué si aucune clé API n'est fournie).
2. Compile instantanément deux documents **PDF A4** (CV d'une page et Lettre de motivation) via le moteur typographique **Typst**.
3. Calcule un diagnostic d'adéquation (**score ATS**, mots-clés couverts, points de vigilance pour l'entretien, message d'approche).
4. Archive les PDF dans un stockage objet Cloud et trace chaque génération de manière asynchrone.

### Exigences fonctionnelles et non fonctionnelles (Cours 7)
- **Exigences fonctionnelles** : soumettre une offre, générer/télécharger le CV et la lettre au format PDF, suivre l'historique des candidatures (statuts, notes) et consulter la télémétrie du stockage Cloud.
- **Exigences non fonctionnelles** :
  - *Disponibilité* : point de terminaison `/health` supervisé et redémarrage automatique des conteneurs.
  - *Sécurité* : aucun secret en clair dans le code source, isolation réseau 3-tiers, identité managée (Managed Identity) et contrôle d'accès RBAC au moindre privilège.
  - *Maîtrise des coûts (FinOps)* : infrastructure adaptée au quota **Azure for Students (100 $)** avec interrupteurs de coût Terraform (`toggles.tf`) et budget mensuel alerté.

---

## 2. Vue d'ensemble de l'architecture

L'architecture suit le **pattern Three-Tier** complété par un traitement **Event-Driven** asynchrone pour le post-traitement des PDF :

```mermaid
flowchart TB
    User(("Utilisateur / Navigateur"))
    LB["Azure Public Load Balancer<br/>(Health Probe : /health)"]

    subgraph VNet["Azure Virtual Network (10.0.0.0/16)"]
        subgraph Front["Front Subnet (10.0.3.0/24) — NSG Front"]
            Web["Web Tier : FastApply UI<br/>(App Service Container Linux)"]
        end
        subgraph Back["Back Subnet (10.0.1.0/24) — NSG Back"]
            API["App Tier : FastAPI + Typst<br/>(App Service Container + Managed Identity)"]
            Func["Serverless : Azure Function<br/>(Queue Trigger Python 3.12)"]
        end
        subgraph Data["Data Subnet (10.0.2.0/24) — NSG Data"]
            DB[("Azure Database for PostgreSQL 16<br/>(Flexible Server — Accès privé)")]
            Storage[("Azure Storage Account<br/>Blobs • Queues • Tables • Files")]
        end
    end

    KV["Azure Key Vault<br/>(Secrets + RBAC)"]
    Monitor["Azure Monitor + Log Analytics<br/>+ Application Insights + 3 Alertes"]
    NAT["Azure NAT Gateway"]
    Gemini(("API Google Gemini"))

    User --> LB --> Web -->|"REST / HTTPS"| API
    API -->|"TCP 5432 (Private DNS)"| DB
    API -->|"Blobs / Queue / Table"| Storage
    Storage -.->|"Queue Trigger (< 64 Ko)"| Func
    API -.->|"Managed Identity (RBAC)"| KV
    API --> NAT --> Gemini
    API --> Monitor
```

### Options envisagées et compromis d'architecture (Cours 7)
| Décision d'architecture | Bénéfice retenu | Compromis accepté |
| :--- | :--- | :--- |
| **Three-Tier + Event-Driven (Queue + Function)** plutôt que microservices complets | Découplage clair entre l'UI, l'API et le traitement asynchrone sans sur-ingénierie | Une seule base PostgreSQL partagée pour les métadonnées applicatives |
| **Services PaaS managés** (App Service, PostgreSQL Flexible Server) plutôt que tout en IaaS | Zéro maintenance système (patching OS géré par Azure) et déploiement rapide | Moins de contrôle sur le noyau sous-jacent ; dépendance aux SKU disponibles sur Azure for Students |
| **Région unique `francecentral`** plutôt que multi-région | Souveraineté des données en France, latence réduite et coût divisé par deux | Résilience limitée à une région (pas de bascule inter-régions active) |

---

## 3. Conception du stockage

Conformément au Cours 2 et au cas d'étude du Cours 7, chaque type de donnée utilise le stockage le plus adapté :

| Service Azure Storage / BDD | Rôle dans FastApply. | Configuration & Justification |
| :--- | :--- | :--- |
| **Azure Database for PostgreSQL 16** (Flexible Server `B_Standard_B1ms`) | Données relationnelles transactionnelles : candidatures, scores ATS, profils, statuts | Accès réseau public désactivé (`public_network_access_enabled = false`), accessible uniquement via le sous-réseau délégué `snet-data-db` et une **Private DNS Zone**. |
| **Azure Blob Storage** (`candidatures-pdfs`, accès privé) | Stockage objet des fichiers binaires PDF générés (CV & Lettre) | Niveau d'accès initial **Hot** (lecture immédiate lors du téléchargement). |
| **Azure Queue Storage** (`pdf-generation-events`) | File de messages asynchrones (< 64 Ko) émis à chaque génération de PDF | Permet de déclencher l'Azure Function Serverless sans bloquer la réponse HTTP à l'utilisateur. |
| **Azure Table Storage** (`candidaturesaudit`) | Journal d'audit NoSQL clé-valeur (`PartitionKey` = Entreprise, `RowKey` = ID horodaté) | Lecture/écriture très rapide et peu coûteuse pour la traçabilité des générations. |
| **Azure Files** (`typst-templates-share`, quota 5 Go) | Partage SMB/NFS prévu pour mutualiser les templates Typst | Permet un montage partagé entre plusieurs instances applicatives. |

### Politique de cycle de vie (Lifecycle Management) et Réplication
- **Cycle de vie des Blobs** (`azurerm_storage_management_policy`) :
  - **0 → 30 jours** : `Hot` (accès fréquent pendant la recherche active).
  - **30 jours** : transition automatique vers `Cool`.
  - **90 jours** : transition vers `Cold`.
  - **180 jours** : archivage (`Archive`) pour conservation à très faible coût.
  - **365 jours** : suppression automatique (`Delete`).
- **Réplication** : configurée en **`LRS`** (Locally Redundant Storage) par défaut via variable Terraform (`storage_replication_type`), car le niveau `Archive` et les contraintes de coût étudiant sont pleinement compatibles avec `LRS`, tout en restant paramétrable vers `ZRS` ou `GRS` en production critique.

---

## 4. Conception du calcul (Compute)

Le projet combine plusieurs modèles de calcul complémentaires (Cours 3) :

1. **PaaS Conteneurisé (`azurerm_linux_web_app` sur `azurerm_service_plan`)** : héberge l'API **FastAPI + Typst** (`api-fastapply-prod`) et le frontal **Web** (`web-fastapply-prod`) à partir d'images Docker stockées dans **Azure Container Registry (`acrfastapplyprod`)**.
   - *Stratégie de mise à l'échelle (Scaling)* : des règles d'**Auto-Scaling horizontal** (`azurerm_monitor_autoscale_setting`) sont définies (1 à 5 instances, Scale-Out si CPU > 75 % sur 5 min, Scale-In si CPU < 25 % sur 10 min). Sur l'abonnement étudiant contraint en quota, le plan utilise le SKU `F1` (et bascule automatiquement vers l'auto-scaling dès que `sku_name` passe en `S1`/`P1v2`).
2. **Serverless (`azurerm_linux_function_app`, plan Consumption `Y1`)** : worker Python 3.12 (`serverless_function/function_app.py`) déclenché à la demande par les événements de la Queue `pdf-generation-events` (*Scale-to-zero*, facturation à l'exécution).
3. **IaaS (`azurerm_linux_virtual_machine`, optionnelle via `var.enable_vm`)** : VM Ubuntu 22.04 LTS authentifiée uniquement par **clé SSH** pour l'administration réseau/bastion. Désactivée par défaut (`enable_vm = false`) suite aux restrictions de capacité `SkuNotAvailable` rencontrées sur `FranceCentral` avec l'abonnement étudiant.

---

## 5. Conception du réseau

Le réseau est structuré dans un **Virtual Network (`vnet-fastapply-prod`)** en **`10.0.0.0/16`** découpé en **3 sous-réseaux** isolés par des **Network Security Groups (NSG)** suivant le principe du moindre privilège :

| Sous-réseau | Plage CIDR | Rôle | Règles NSG principales |
| :--- | :--- | :--- | :--- |
| **`snet-front-web`** | `10.0.3.0/24` | Exposition Web Tier / Load Balancer | **Allow** HTTPS (443) & HTTP (80/8080) depuis Internet (Priorité 100) ; **Deny** tout autre trafic entrant. |
| **`snet-back-app`** | `10.0.1.0/24` | Application Tier (API FastAPI, Function, VM) | **Allow** port 8000 uniquement depuis `10.0.3.0/24` (Priorité 120) ; **Deny** accès direct depuis Internet (Priorité 200). |
| **`snet-data-db`** | `10.0.2.0/24` | Data Tier (PostgreSQL délégation) | **Allow** TCP 5432 uniquement depuis `10.0.1.0/24` (Priorité 130) ; **Deny** depuis Front (`210`) et Internet (`220`). |

### Flux de communication et sortie Internet sécurisée
- **Entrée publique** : un **Azure Public Load Balancer** (`pip-lb-fastapply`) avec **Health Probe** HTTP sur `/health` distribue le trafic entrant.
- **Sortie privée** : une **Azure NAT Gateway** (`nat-fastapply-back`) associée à la **Route Table** permet à l'API d'appeler l'API externe **Google Gemini** sans exposer d'adresse IP publique sur le tier applicatif.

---

## 6. Ingénierie Cloud Native

### Organisation de l'IaC (Terraform) et Remote State
L'infrastructure est découpée en **4 modules Terraform** spécialisés dans `infrastructure/` :
- `modules/network` : VNet, sous-réseaux, NSGs, Route Table, NAT Gateway, Load Balancer, DNS Zone.
- `modules/database` : Storage Account (Blobs, Files, Queues, Tables, Lifecycle) et PostgreSQL Flexible Server.
- `modules/compute` : ACR, App Service Plan, Web Apps Docker, Auto-Scaling, Azure Function, VM SSH.
- `modules/security_monitoring` : Key Vault, RBAC, Policy Assignment, Log Analytics, Application Insights, Alertes et Budget FinOps.
- **Remote State** : un bloc `backend "azurerm"` (avec verrouillage natif via Blob Lease Azure Storage) est prévu dans `infrastructure/main.tf` pour centraliser l'état Terraform en équipe.

### Stratégie Git et Pipeline CI/CD (GitHub Actions)
- **Protection de `main`** : tout développement passe par une branche dédiée et une Pull Request validée par le pipeline CI avant fusion.
- **Pipeline CI/CD (`.github/workflows/ci-cd.yml`)** :
  1. `build-and-test` : installation des dépendances Python et exécution de la suite `pytest -v` (`backend/test_main.py`) en mode déterministe sans exposer de secret.
  2. `terraform-validate` : vérification stricte du formatage (`terraform fmt -check -recursive`), `terraform init -backend=false` et `terraform validate`.
  3. `docker-build` : construction des images Docker (`backend`, `frontend-web`, `frontend`).
  4. `deploy-azure` : déploiement automatisé sur `main` via `azure/login@v2` si `AZURE_CREDENTIALS` est configuré.

### Application des 12 Facteurs (Twelve-Factor App)
- **I. Codebase** : code suivi sous Git, un dépôt applicatif et un dépôt infrastructure.
- **II. Dependencies** : dépendances figées explicitement dans `requirements.txt`.
- **III. Config** : configuration injectée par variables d'environnement (`DATABASE_URL`, `GEMINI_API_KEY`, `AZURE_STORAGE_CONNECTION_STRING`), jamais en dur dans le code.
- **IV. Backing Services** : PostgreSQL et Azure Storage traités comme des ressources attachées interchangeables (avec bascule locale SQLite/Azurite pour le développement).
- **VI. Processes** : API FastAPI stateless ; les fichiers PDF ne restent pas sur le disque local des conteneurs mais sont persistés dans PostgreSQL et Azure Blob Storage.
- **IX. Disposability** : démarrage rapide via Uvicorn et arrêt propre sans perte d'état.

---

## 7. Sécurité, gouvernance et supervision

### Modèle d'identités, RBAC et gestion des secrets (Cours 6)
- **Managed Identity** (`azurerm_user_assigned_identity.app_identity`) : assignée aux Web Apps et à la Function App pour s'authentifier auprès des services Azure sans stocker de mot de passe applicatif.
- **Azure Key Vault** (`kv-fastapply-prod`) : centralise les secrets sensibles (`db-admin-password`, `azure-storage-connection-string`, `gemini-api-key`) avec autorisation RBAC activée (`enable_rbac_authorization = true`).
- **Mot de passe BDD sans secret versionné** : généré dynamiquement par `random_password` lors du `terraform apply` et injecté directement dans Key Vault.
- **RBAC au moindre privilège** : l'identité de l'application reçoit uniquement les rôles granulaires nécessaires (`Key Vault Secrets User`, `Storage Blob Data Contributor`, `Storage Queue Data Contributor`, `Storage Table Data Contributor`), jamais `Contributor` au niveau de la souscription.

### Gouvernance et Policies as Code
- **Convention de nommage homogène** : `<type>-fastapply-<env>` (ex. `rg-fastapply-prod`, `vnet-fastapply-prod`, `kv-fastapply-prod`).
- **Tags obligatoires sur toutes les ressources** : `owner`, `project`, `environment` propagés via `local.common_tags`.
- **Policy as Code** : attribution de la stratégie Azure intégrée *"Require a tag on resources"* (`azurerm_resource_group_policy_assignment.require_owner_tag`) imposant le tag `owner` sur le Resource Group.

### Observabilité, SLI/SLO/SLA et Alertes actionnables
- **3 Piliers** : **Log Analytics Workspace** (`law-fastapply-prod`, rétention 30 jours) pour les logs centralisés, **Application Insights** (`appi-fastapply-prod`) pour les traces distribuées, et **Azure Monitor** pour les métriques (Four Golden Signals : *Latency, Traffic, Errors, Saturation*).
- **Objectifs de fiabilité (SLO)** :
  - *SLI* : pourcentage de réponses HTTP non-5xx sur `/health` et `/generate`.
  - *SLO* : **99,5 %** de succès sur 30 jours glissants (*Error Budget* de **0,5 %**, soit ~3 h 36 min/mois).
- **3 Règles d'alerte configurées** (reliées à l'Action Group email `ag-fastapply-prod`) :
  1. `alert-fastapply-http5xx` (Sévérité 1) : déclenchée si `Http5xx > 5` sur 5 min.
  2. `alert-fastapply-latency` (Sévérité 2) : déclenchée si `AverageResponseTime > 3s` sur 5 min.
  3. `alert-fastapply-cpu-high` (Sévérité 2) : déclenchée si `CpuPercentage > 80%` sur 5 min.
- **FinOps** : un **Budget Azure** (`budget-fastapply-prod`) de **25 $/mois** envoie une alerte automatique à partir de 80 % de consommation.

---

## 8. Analyse des coûts (FinOps)

Estimation mensuelle sur la région **France Central** :

| Ressource | Mode Démo / Azure for Students | Mode Production Standard |
| :--- | :--- | :--- |
| App Service Plan (`asp-fastapply-prod`) | `F1` Free : **0,00 $** | `P1v2` : ~73,00 $ |
| Azure PostgreSQL (`B_Standard_B1ms`, 32 Go) | ~12,50 $ | ~12,50 $ |
| Azure Storage Account (`LRS`, Blobs/Queues/Tables) | < 0,50 $ | ~1,50 $ |
| Azure Container Registry (`Basic`) | ~5,00 $ | ~5,00 $ |
| Azure Function (`Y1` Consumption) | **0,00 $** (1M exécutions gratuites) | ~0,20 $ |
| NAT Gateway + Public IP | ~32,00 $ + ~3,00 $ | ~35,00 $ |
| Key Vault + Log Analytics / App Insights | < 1,00 $ | ~3,00 $ |
| **Total estimé / mois** | **~54 $/mois** *(détruit hors démo)* | **~130 $/mois** |

> Pour préserver le crédit étudiant de **100 $**, des scripts 1-clic (`deployer_azure.bat` / `stopper_azure.bat`) et des interrupteurs Terraform (`toggles.tf`) permettent de déployer et détruire l'infrastructure à la demande.

---

## 9. Limites et enseignements tirés

1. **Quotas et restrictions Azure for Students** : le déploiement initial en `P1v2` et l'instanciation de la VM `Standard_B2s` / `Standard_B2ts_v2` en `FranceCentral` ont échoué (`Unauthorized` quota P1v2 = 0 et `SkuNotAvailable`), tout comme `azurerm_cdn_profile` classique (déprécié) et `tierToArchive` avec `ZRS`.
   - *Solution apportée* : passage au plan `F1`, migration vers `LRS`, ajout de `toggles.tf` pour la VM et le CDN Front Door.
2. **Sécurité & Secrets** : suppression des mots de passe par défaut dans `variables.tf` au profit de `random_password` + **Azure Key Vault** + **Managed Identity**.
3. **Améliorations futures** : activer le SKU `P1v2` avec VNet Integration complète sur l'App Service et configurer un tableau de bord Azure Monitor Workbook dédié pour la soutenance.

---

## 10. Annexes

### Liens du projet (Dépôts GitHub & Application déployée)
- **Dépôt Application (GitHub)** : https://github.com/Mici122/fastapply-app
- **Dépôt Infrastructure & Rapport (GitHub)** : https://github.com/Mici122/fastapply-infra
- **URL Publique Web (Azure App Service)** : https://web-fastapply-prod.azurewebsites.net
- **URL API & Health Check (Azure App Service)** : https://api-fastapply-prod.azurewebsites.net/health

### Opérations manuelles d'initialisation (Remote State)
Si le Remote State Azure Blob Storage est activé en production, il est initialisé une seule fois avant `terraform init` :
```bash
az group create --name rg-terraform-state --location francecentral
az storage account create --name stfastapplytfstate --resource-group rg-terraform-state --sku Standard_LRS
az storage container create --name tfstate --account-name stfastapplytfstate
```

### Déploiement complet depuis zéro
```powershell
# 1. Connexion Azure
az login

# 2. Initialisation et déploiement IaC
cd infrastructure
terraform init
terraform plan
terraform apply -auto-approve

# 3. Ou en 1 clic sous Windows :
..\deployer_azure.bat
```

### Destruction propre de l'infrastructure (FinOps)
```powershell
cd infrastructure
terraform destroy -auto-approve
# Ou via le script : ..\stopper_azure.bat
```
