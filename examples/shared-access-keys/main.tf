terraform {
  required_version = ">= 1.7.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0, < 5.0"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "example" {
  name     = "rg-servicebus-sas"
  location = "westeurope"
}

# For legacy clients that cannot use Microsoft Entra ID. Prefer role_assignments where possible.
module "service_bus" {
  source = "../.."

  resource_group_name = azurerm_resource_group.example.name
  location            = azurerm_resource_group.example.location

  workload    = "legacy"
  environment = "dev"

  # SAS keys are off by default; they must be switched on to use authorization rules
  local_auth_enabled = true

  queues = {
    invoices = {
      # Least privilege: a dedicated send-only and listen-only key for this queue
      authorization_rules = {
        producer = { send = true }
        consumer = { listen = true }
      }
    }
  }

  tags = {
    environment = "dev"
    managed-by  = "terraform"
  }
}

output "connection_strings" {
  description = "SAS connection strings, keyed by scope and rule. Treat these as secrets."
  value       = module.service_bus.authorization_rule_connection_strings
  sensitive   = true
}
