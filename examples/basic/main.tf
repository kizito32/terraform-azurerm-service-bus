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

variable "sender_principal_id" {
  description = "Object ID of the identity (for example an app's managed identity) allowed to send messages. Optional."
  type        = string
  default     = null
}

variable "receiver_principal_id" {
  description = "Object ID of the identity allowed to receive messages. Optional."
  type        = string
  default     = null
}

resource "azurerm_resource_group" "example" {
  name     = "rg-servicebus-basic"
  location = "westeurope"
}

module "service_bus" {
  source = "../.."

  resource_group_name = azurerm_resource_group.example.name
  location            = azurerm_resource_group.example.location

  # Becomes the namespace name "sb-orders-dev"
  workload    = "orders"
  environment = "dev"

  queues = {
    orders = {
      max_delivery_count  = 5
      default_message_ttl = "P1D"
    }
  }

  topics = {
    order-events = {
      subscriptions = {
        billing  = {}
        shipping = {}
      }
    }
  }

  # No SAS keys: access is granted to Microsoft Entra ID identities
  role_assignments = merge(
    var.sender_principal_id == null ? {} : {
      sender = { principal_id = var.sender_principal_id, role = "Sender" }
    },
    var.receiver_principal_id == null ? {} : {
      receiver = { principal_id = var.receiver_principal_id, role = "Receiver" }
    }
  )

  tags = {
    environment = "dev"
    managed-by  = "terraform"
  }
}

output "namespace_endpoint" {
  description = "URL clients connect to."
  value       = module.service_bus.namespace_endpoint
}

output "queue_ids" {
  description = "Queue resource IDs."
  value       = module.service_bus.queue_ids
}
