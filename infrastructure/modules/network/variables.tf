variable "project_name" { type = string }
variable "environment" { type = string }
variable "location" { type = string }
variable "resource_group_name" { type = string }
variable "tags" { type = map(string) }
variable "vnet_address_space" { type = string }
variable "front_subnet_prefix" { type = string }
variable "back_subnet_prefix" { type = string }
variable "data_subnet_prefix" { type = string }
variable "enable_cdn" {
  type    = bool
  default = false
}

output "vnet_id" {
  value = azurerm_virtual_network.vnet.id
}

output "front_subnet_id" {
  value = azurerm_subnet.front.id
}

output "back_subnet_id" {
  value = azurerm_subnet.back.id
}

output "data_subnet_id" {
  value = azurerm_subnet.data.id
}

output "load_balancer_public_ip" {
  value = azurerm_public_ip.lb_pip.ip_address
}

output "cdn_endpoint_hostname" {
  value = var.enable_cdn ? azurerm_cdn_frontdoor_endpoint.cdn_endpoint[0].host_name : "CDN désactivé (enable_cdn = false)"
}

