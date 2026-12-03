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

variable "log_analytics_workspace_id" {
  description = "ID of an existing Log Analytics workspace to send logs and metrics to. Leave null to skip diagnostics."
  type        = string
  default     = null
}

variable "app_principals" {
  description = "Object IDs of the identities that may send messages, keyed by a name you choose."
  type        = map(string)
  default     = {}
}

variable "worker_principal_id" {
  description = "Object ID of the identity that processes the order queue. Optional."
  type        = string
  default     = null
}

variable "allowed_ip_ranges" {
  description = "Public IP ranges allowed through the namespace firewall."
  type        = list(string)
  default     = ["203.0.113.0/24"]
}

resource "azurerm_resource_group" "example" {
  name     = "rg-servicebus-complete"
  location = "westeurope"
}

module "service_bus" {
  source = "../.."

  resource_group_name = azurerm_resource_group.example.name
  location            = azurerm_resource_group.example.location

  name_prefix = "sb"
  workload    = "platform"
  environment = "prod"
  name_suffix = "001"

  # Dedicated capacity, firewall rules and a managed identity need the Premium tier
  sku                          = "Premium"
  capacity                     = 2
  premium_messaging_partitions = 2
  minimum_tls_version          = "1.3"

  identity = {
    type = "SystemAssigned"
  }

  network_rule_set = {
    default_action           = "Deny"
    trusted_services_allowed = true
    ip_rules                 = var.allowed_ip_ranges
  }

  queues = {
    orders = {
      lock_duration                        = "PT2M"
      max_delivery_count                   = 5
      requires_session                     = true
      requires_duplicate_detection         = true
      default_message_ttl                  = "P14D"
      dead_lettering_on_message_expiration = true
    }

    # Messages that fail processing are forwarded here for inspection
    orders-review = {
      default_message_ttl = "P30D"
    }
  }

  topics = {
    order-events = {
      requires_duplicate_detection = true

      subscriptions = {
        # Only invoice events
        billing = {
          max_delivery_count = 10
          rules = {
            invoices = {
              filter_type = "SqlFilter"
              sql_filter  = "eventType = 'invoice'"
            }
          }
        }

        # Only events from the web channel, and failed ones go to the review queue
        web-audit = {
          forward_dead_lettered_messages_to = "orders-review"
          rules = {
            web-only = {
              filter_type = "CorrelationFilter"
              correlation_filter = {
                properties = { channel = "web" }
              }
            }
          }
        }
      }
    }
  }

  role_assignments = merge(
    {
      for name, principal_id in var.app_principals : "sender-${name}" => {
        principal_id = principal_id
        role         = "Sender"
        topic        = "order-events"
      }
    },
    var.worker_principal_id == null ? {} : {
      order-worker = {
        principal_id = var.worker_principal_id
        role         = "Receiver"
        queue        = "orders"
      }
    }
  )

  log_analytics_workspace_id = var.log_analytics_workspace_id

  tags = {
    environment = "prod"
    managed-by  = "terraform"
  }
}

output "namespace_id" {
  description = "Namespace resource ID."
  value       = module.service_bus.namespace_id
}

output "namespace_endpoint" {
  description = "URL clients connect to."
  value       = module.service_bus.namespace_endpoint
}

output "identity_principal_id" {
  description = "Principal ID of the namespace's managed identity."
  value       = module.service_bus.identity_principal_id
}

output "subscription_ids" {
  description = "Subscription resource IDs."
  value       = module.service_bus.subscription_ids
}
