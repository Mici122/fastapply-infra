# FastApply. — Infrastructure Repository (Terraform IaC + Rapport de Rendu)

> **Projet Cloud Computing — JUNIA ISEN**  
> **Enseignant :** Maximilien Walbecq  
> **Dépôt :** Infrastructure Repository (2/2) — Contient l'IaC modulaire Terraform, le pipeline CI et le rapport de rendu dans `docs/delivery-report.md`.

## Architecture provisionnée sur Microsoft Azure
- **`modules/network`** : VNet (`10.0.0.0/16`), 3 sous-réseaux (`Front`, `Back`, `Data`), NSGs moindre privilège, Route Table, NAT Gateway, Public Load Balancer (`/health`), DNS Zone.
- **`modules/database`** : Azure Database for PostgreSQL 16 (accès privé via Private DNS Zone) + Azure Storage Account (Blobs + Lifecycle Management `Hot -> Cool -> Cold -> Archive -> Delete`, Files, Queues, Tables).
- **`modules/compute`** : Azure Container Registry (ACR), App Service Plan & Linux Web Apps conteneurisées, Auto-Scaling horizontal, Azure Function Serverless (Queue Trigger), VM Linux SSH (optionnelle).
- **`modules/security_monitoring`** : Managed Identity, Azure Key Vault, RBAC moindre privilège, Azure Policy (`Require a tag on resources`), Log Analytics, Application Insights, 3 règles d'alerte + Action Group, Budget FinOps.

## Rapport de rendu
Le rapport complet (10 sections exigées) est disponible ici : **[`docs/delivery-report.md`](./docs/delivery-report.md)**.

## Déploiement depuis zéro
```powershell
az login
cd infrastructure
terraform init
terraform plan
terraform apply -auto-approve
```

## Destruction propre (FinOps)
```powershell
cd infrastructure
terraform destroy -auto-approve
```

## Validation CI (GitHub Actions)
Le pipeline `.github/workflows/ci-infra.yml` exécute `terraform fmt -check -recursive`, `terraform init -backend=false` et `terraform validate` sur chaque `push` et `pull_request` vers `main`.
