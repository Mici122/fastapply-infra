# ==============================================================================
# MODULE NETWORK (Cours 4 : Network on the Cloud)
# Implémente exactement l'architecture 3-tiers des Slides 33, 34 et 71 :
# - Virtual Network (VNet 10.0.0.0/16)
# - 3 Subnets : Front (10.0.3.0/24), Back (10.0.1.0/24), Data (10.0.2.0/24)
# - Network Security Groups (NSGs) selon le principe du moindre privilège
# - Route Table explicite (Local VNet + Internet)
# - NAT Gateway sur le sous-réseau privé Back (pour appeler l'API Gemini en sortant)
# - Public Load Balancer + Health Probe (/health)
# - Azure DNS Zone (enregistrements A et CNAME) + Azure CDN
# ==============================================================================

# 1. Virtual Network (VNet)
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-${var.project_name}-${var.environment}"
  address_space       = [var.vnet_address_space]
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

# 2. Les 3 Sous-réseaux (Subnets - Cours 4 Slide 71)
resource "azurerm_subnet" "front" {
  name                 = "snet-front-web"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.front_subnet_prefix]
}

resource "azurerm_subnet" "back" {
  name                 = "snet-back-app"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.back_subnet_prefix]
}

resource "azurerm_subnet" "data" {
  name                 = "snet-data-db"
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.data_subnet_prefix]

  delegation {
    name = "fs"
    service_delegation {
      name = "Microsoft.DBforPostgreSQL/flexibleServers"
      actions = [
        "Microsoft.Network/virtualNetworks/subnets/join/action",
      ]
    }
  }
}

# 3. Network Security Groups (NSGs - Cours 4 Slide 33 : 3-Tier Least Privilege)
# --- NSG Front (Web Tier) ---
resource "azurerm_network_security_group" "front_nsg" {
  name                = "nsg-front-web"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  # Priority 100 : Autoriser HTTPS (443) et Streamlit (8501) depuis Internet
  security_rule {
    name                       = "Allow-Internet-HTTPS-Inbound"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["80", "443", "8501"]
    source_address_prefix      = "Internet"
    destination_address_prefix = var.front_subnet_prefix
  }
}

# --- NSG Back (Application Tier) ---
resource "azurerm_network_security_group" "back_nsg" {
  name                = "nsg-back-app"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  # Priority 120 (Cours 4 Slide 33) : Autoriser uniquement le Web Tier vers l'API (8000)
  security_rule {
    name                       = "Allow-WebTier-To-AppTier"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "8000"
    source_address_prefix      = var.front_subnet_prefix
    destination_address_prefix = var.back_subnet_prefix
  }

  # Priority 200 (Cours 4 Slide 33) : Bloquer l'accès direct depuis Internet vers l'App Tier
  security_rule {
    name                       = "Deny-Internet-To-AppTier"
    priority                   = 200
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "Internet"
    destination_address_prefix = var.back_subnet_prefix
  }
}

# --- NSG Data (Database Tier) ---
resource "azurerm_network_security_group" "data_nsg" {
  name                = "nsg-data-db"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  # Priority 130 (Cours 4 Slide 33) : Autoriser uniquement l'App Tier vers PostgreSQL (5432)
  security_rule {
    name                       = "Allow-AppTier-To-DataTier-Postgres"
    priority                   = 130
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "5432"
    source_address_prefix      = var.back_subnet_prefix
    destination_address_prefix = var.data_subnet_prefix
  }

  # Priority 210 (Cours 4 Slide 33) : Bloquer le Web Tier vers le Data Tier
  security_rule {
    name                       = "Deny-WebTier-To-DataTier"
    priority                   = 210
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = var.front_subnet_prefix
    destination_address_prefix = var.data_subnet_prefix
  }

  # Priority 220 (Cours 4 Slide 33) : Bloquer Internet vers le Data Tier
  security_rule {
    name                       = "Deny-Internet-To-DataTier"
    priority                   = 220
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "Internet"
    destination_address_prefix = var.data_subnet_prefix
  }
}

# Associations Subnets <-> NSGs
resource "azurerm_subnet_network_security_group_association" "front" {
  subnet_id                 = azurerm_subnet.front.id
  network_security_group_id = azurerm_network_security_group.front_nsg.id
}

resource "azurerm_subnet_network_security_group_association" "back" {
  subnet_id                 = azurerm_subnet.back.id
  network_security_group_id = azurerm_network_security_group.back_nsg.id
}

resource "azurerm_subnet_network_security_group_association" "data" {
  subnet_id                 = azurerm_subnet.data.id
  network_security_group_id = azurerm_network_security_group.data_nsg.id
}

# 4. Route Table (Cours 4 Slide 28)
resource "azurerm_route_table" "main_rt" {
  name                = "rt-${var.project_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  route {
    name           = "Local-VNet-Traffic"
    address_prefix = var.vnet_address_space
    next_hop_type  = "VnetLocal"
  }

  route {
    name           = "Outbound-Internet-Traffic"
    address_prefix = "0.0.0.0/0"
    next_hop_type  = "Internet"
  }
}

# 5. NAT Gateway (Cours 4 Slide 43-45 : permet au Back Subnet privé d'appeler
#    l'API externe Gemini et de télécharger les paquets sans être joignable depuis Internet)
resource "azurerm_public_ip" "nat_pip" {
  name                = "pip-nat-${var.project_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway" "back_nat" {
  name                = "nat-${var.project_name}-back"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku_name            = "Standard"
  tags                = var.tags
}

resource "azurerm_nat_gateway_public_ip_association" "nat_pip_assoc" {
  nat_gateway_id       = azurerm_nat_gateway.back_nat.id
  public_ip_address_id = azurerm_public_ip.nat_pip.id
}

resource "azurerm_subnet_nat_gateway_association" "back_nat_assoc" {
  subnet_id      = azurerm_subnet.back.id
  nat_gateway_id = azurerm_nat_gateway.back_nat.id
}

# 6. Azure Load Balancer + Health Probe (Cours 4 Slide 46-54)
resource "azurerm_public_ip" "lb_pip" {
  name                = "pip-lb-${var.project_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_lb" "public_lb" {
  name                = "lb-${var.project_name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "Standard"
  tags                = var.tags

  frontend_ip_configuration {
    name                 = "PublicIPAddress"
    public_ip_address_id = azurerm_public_ip.lb_pip.id
  }
}

resource "azurerm_lb_backend_address_pool" "front_pool" {
  loadbalancer_id = azurerm_lb.public_lb.id
  name            = "FrontEndAddressPool"
}

# Health Check Probe (Cours 4 Slide 51 : vérifie /health avant d'envoyer du trafic)
resource "azurerm_lb_probe" "health_probe" {
  loadbalancer_id     = azurerm_lb.public_lb.id
  name                = "http-health-probe"
  protocol            = "Http"
  port                = 8501
  request_path        = "/_stcore/health"
  interval_in_seconds = 15
  number_of_probes    = 2
}

resource "azurerm_lb_rule" "http_rule" {
  loadbalancer_id                = azurerm_lb.public_lb.id
  name                           = "HTTP-LoadBalancer-Rule"
  protocol                       = "Tcp"
  frontend_port                  = 80
  backend_port                   = 8501
  frontend_ip_configuration_name = "PublicIPAddress"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.front_pool.id]
  probe_id                       = azurerm_lb_probe.health_probe.id
}

# 7. DNS Zone : Enregistrements A & CNAME avec TTL (Cours 4 Slide 55-64)
resource "azurerm_dns_zone" "public_dns" {
  name                = "${var.project_name}.junia-cloud.fr"
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_dns_a_record" "root_a" {
  name                = "@"
  zone_name           = azurerm_dns_zone.public_dns.name
  resource_group_name = var.resource_group_name
  ttl                 = 3600
  records             = [azurerm_public_ip.lb_pip.ip_address]
}

resource "azurerm_dns_cname_record" "www_cname" {
  name                = "www"
  zone_name           = azurerm_dns_zone.public_dns.name
  resource_group_name = var.resource_group_name
  ttl                 = 3600
  record              = azurerm_dns_zone.public_dns.name
}

# 8. Content Delivery Network (CDN - Cours 4 Slide 65-70 : Edge Servers & Caching)
# « Azure CDN from Microsoft (classic) » ne permet plus de créer de profil :
# son remplaçant officiel est Azure Front Door (Standard), qui fait CDN + edge caching.
# Désactivé par défaut (enable_cdn = false) : ~35 $/mois de frais fixes, trop coûteux
# pour un abonnement Azure for Students. Activer avec : terraform apply -var="enable_cdn=true"
resource "azurerm_cdn_frontdoor_profile" "cdn" {
  count               = var.enable_cdn ? 1 : 0
  name                = "afd-${var.project_name}"
  resource_group_name = var.resource_group_name
  sku_name            = "Standard_AzureFrontDoor"
}

resource "azurerm_cdn_frontdoor_endpoint" "cdn_endpoint" {
  count                    = var.enable_cdn ? 1 : 0
  name                     = "fde-${var.project_name}-${var.environment}"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.cdn[0].id
}

resource "azurerm_cdn_frontdoor_origin_group" "lb_group" {
  count                    = var.enable_cdn ? 1 : 0
  name                     = "og-loadbalancer"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.cdn[0].id

  load_balancing {}

  health_probe {
    protocol            = "Http"
    path                = "/healthz"
    request_type        = "GET"
    interval_in_seconds = 60
  }
}

resource "azurerm_cdn_frontdoor_origin" "lb_origin" {
  count                          = var.enable_cdn ? 1 : 0
  name                           = "loadbalancer-origin"
  cdn_frontdoor_origin_group_id  = azurerm_cdn_frontdoor_origin_group.lb_group[0].id
  host_name                      = azurerm_public_ip.lb_pip.ip_address
  origin_host_header             = azurerm_public_ip.lb_pip.ip_address
  http_port                      = 80
  https_port                     = 443
  certificate_name_check_enabled = false
  enabled                        = true
}

resource "azurerm_cdn_frontdoor_route" "default_route" {
  count                         = var.enable_cdn ? 1 : 0
  name                          = "route-default"
  cdn_frontdoor_endpoint_id     = azurerm_cdn_frontdoor_endpoint.cdn_endpoint[0].id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.lb_group[0].id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.lb_origin[0].id]
  supported_protocols           = ["Http", "Https"]
  patterns_to_match             = ["/*"]
  forwarding_protocol           = "HttpOnly"
  https_redirect_enabled        = false

  # Mise en cache sur les edge servers (Cours 4 Slide 67)
  cache {
    query_string_caching_behavior = "IgnoreQueryString"
    compression_enabled           = true
    content_types_to_compress     = ["text/html", "text/css", "application/javascript"]
  }
}

