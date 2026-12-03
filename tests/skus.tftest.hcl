mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
  workload            = "orders"
  environment         = "dev"
}

run "standard_uses_zero_capacity" {
  command = plan

  assert {
    condition     = azurerm_servicebus_namespace.this.capacity == 0
    error_message = "Non-premium tiers must use capacity 0."
  }
}

run "premium_defaults_to_one_messaging_unit" {
  command = plan

  variables {
    sku = "Premium"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.capacity == 1
    error_message = "A premium namespace should default to one messaging unit."
  }
}

run "premium_honours_capacity_and_partitions" {
  command = plan

  variables {
    sku                          = "Premium"
    capacity                     = 4
    premium_messaging_partitions = 2
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.capacity == 4
    error_message = "The requested capacity should be used."
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.premium_messaging_partitions == 2
    error_message = "The requested partitions should be used."
  }
}

run "rejects_an_unknown_sku" {
  command = plan

  variables {
    sku = "Gold"
  }

  expect_failures = [var.sku]
}

run "rejects_an_unsupported_capacity" {
  command = plan

  variables {
    sku      = "Premium"
    capacity = 3
  }

  expect_failures = [var.capacity]
}

run "rejects_capacity_on_standard" {
  command = plan

  variables {
    capacity = 2
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "rejects_partitions_on_standard" {
  command = plan

  variables {
    premium_messaging_partitions = 2
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "basic_supports_queues" {
  command = plan

  variables {
    sku    = "Basic"
    queues = { orders = {} }
  }

  assert {
    condition     = length(azurerm_servicebus_queue.this) == 1
    error_message = "Basic should support queues."
  }
}

run "rejects_topics_on_basic" {
  command = plan

  variables {
    sku    = "Basic"
    topics = { events = {} }
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "rejects_network_rules_on_standard" {
  command = plan

  variables {
    network_rule_set = {
      ip_rules = ["203.0.113.0/24"]
    }
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "premium_supports_network_rules" {
  command = plan

  variables {
    sku = "Premium"
    network_rule_set = {
      ip_rules = ["203.0.113.0/24"]
      network_rules = [
        { subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/vnet/subnets/app" }
      ]
    }
  }

  assert {
    condition     = length(azurerm_servicebus_namespace.this.network_rule_set) == 1
    error_message = "The network rule set should be configured."
  }
}

run "network_rules_deny_by_default" {
  command = plan

  variables {
    sku              = "Premium"
    network_rule_set = {}
  }

  assert {
    condition     = one(azurerm_servicebus_namespace.this.network_rule_set).default_action == "Deny"
    error_message = "When a rule set is supplied, traffic should be denied by default."
  }
}

run "configures_a_system_assigned_identity" {
  command = plan

  variables {
    identity = { type = "SystemAssigned" }
  }

  assert {
    condition     = length(azurerm_servicebus_namespace.this.identity) == 1
    error_message = "A system-assigned identity should be configured."
  }
}

run "rejects_a_user_assigned_identity_without_ids" {
  command = plan

  variables {
    identity = { type = "UserAssigned" }
  }

  expect_failures = [var.identity]
}
