// Apply-mode tests make the real provider code parse resource IDs, so the mocked
// resources need IDs in the shape Azure uses.
mock_provider "azurerm" {
  mock_resource "azurerm_servicebus_namespace" {
    defaults = {
      id       = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ServiceBus/namespaces/sb-orders-dev"
      endpoint = "https://sb-orders-dev.servicebus.windows.net:443/"
    }
  }

  mock_resource "azurerm_servicebus_queue" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ServiceBus/namespaces/sb-orders-dev/queues/orders"
    }
  }

  mock_resource "azurerm_servicebus_topic" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ServiceBus/namespaces/sb-orders-dev/topics/events"
    }
  }

  mock_resource "azurerm_servicebus_subscription" {
    defaults = {
      id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-test/providers/Microsoft.ServiceBus/namespaces/sb-orders-dev/topics/events/subscriptions/billing"
    }
  }
}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
  workload            = "orders"
  environment         = "dev"
}

run "exposes_identifiers_for_everything_it_creates" {
  command = apply

  variables {
    identity = { type = "SystemAssigned" }
    queues   = { orders = {} }
    topics = {
      events = {
        subscriptions = { billing = {} }
      }
    }
  }

  assert {
    condition     = output.namespace_name == "sb-orders-dev"
    error_message = "The namespace name should be exported."
  }

  assert {
    condition     = contains(keys(output.queue_ids), "orders")
    error_message = "The queue ID should be exported by queue name."
  }

  assert {
    condition     = contains(keys(output.topic_ids), "events")
    error_message = "The topic ID should be exported by topic name."
  }

  assert {
    condition     = contains(keys(output.subscription_ids), "events/billing")
    error_message = "The subscription ID should be exported as <topic>/<subscription>."
  }

  assert {
    condition     = output.identity_principal_id != null
    error_message = "The identity principal ID should be exported when an identity is configured."
  }
}

run "has_no_connection_strings_without_sas_rules" {
  command = apply

  assert {
    condition     = length(nonsensitive(output.authorization_rule_connection_strings)) == 0
    error_message = "No connection strings should be exported when no SAS rules are defined."
  }

  assert {
    condition     = output.identity_principal_id == null
    error_message = "No principal ID should be exported without an identity."
  }
}

run "exports_connection_strings_for_sas_rules" {
  command = apply

  variables {
    local_auth_enabled = true
    authorization_rules = {
      admin = { listen = true, send = true, manage = true }
    }
    queues = {
      orders = { authorization_rules = { app = { send = true } } }
    }
  }

  assert {
    condition = (
      contains(keys(nonsensitive(output.authorization_rule_connection_strings)), "namespace/admin")
      && contains(keys(nonsensitive(output.authorization_rule_connection_strings)), "queue/orders/app")
    )
    error_message = "Connection strings should be keyed by scope and rule name."
  }
}
