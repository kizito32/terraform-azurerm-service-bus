mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
  workload            = "orders"
  environment         = "dev"
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = azurerm_servicebus_namespace.this.minimum_tls_version == "1.2"
    error_message = "TLS 1.2 should be the default minimum."
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.local_auth_enabled == false
    error_message = "SAS keys should be disabled by default."
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.sku == "Standard"
    error_message = "Standard should be the default tier."
  }
}

run "accepts_tls_1_2_explicitly" {
  command = plan

  variables {
    minimum_tls_version = "1.2"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.minimum_tls_version == "1.2"
    error_message = "TLS 1.2 should be accepted."
  }
}

run "rejects_an_outdated_tls_version" {
  command = plan

  variables {
    minimum_tls_version = "1.0"
  }

  expect_failures = [var.minimum_tls_version]
}

run "rejects_tls_1_3_until_the_provider_supports_it" {
  command = plan

  variables {
    minimum_tls_version = "1.3"
  }

  expect_failures = [var.minimum_tls_version]
}

run "rejects_namespace_sas_rules_when_local_auth_is_off" {
  command = plan

  variables {
    authorization_rules = {
      admin = { listen = true, send = true, manage = true }
    }
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "rejects_queue_sas_rules_when_local_auth_is_off" {
  command = plan

  variables {
    queues = {
      orders = {
        authorization_rules = {
          app = { send = true }
        }
      }
    }
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "rejects_topic_sas_rules_when_local_auth_is_off" {
  command = plan

  variables {
    topics = {
      events = {
        authorization_rules = {
          app = { listen = true }
        }
      }
    }
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "allows_sas_rules_when_local_auth_is_on" {
  command = plan

  variables {
    local_auth_enabled = true
    authorization_rules = {
      admin = { listen = true, send = true, manage = true }
    }
    queues = {
      orders = {
        authorization_rules = {
          app = { send = true }
        }
      }
    }
    topics = {
      events = {
        authorization_rules = {
          reader = { listen = true }
        }
      }
    }
  }

  assert {
    condition     = length(azurerm_servicebus_namespace_authorization_rule.this) == 1
    error_message = "The namespace rule should be created."
  }

  assert {
    condition     = length(azurerm_servicebus_queue_authorization_rule.this) == 1
    error_message = "The queue rule should be created."
  }

  assert {
    condition     = length(azurerm_servicebus_topic_authorization_rule.this) == 1
    error_message = "The topic rule should be created."
  }
}

run "rejects_manage_without_listen_and_send" {
  command = plan

  variables {
    local_auth_enabled = true
    authorization_rules = {
      broken = { manage = true }
    }
  }

  expect_failures = [var.authorization_rules]
}

run "rejects_a_rule_with_no_permissions" {
  command = plan

  variables {
    local_auth_enabled = true
    authorization_rules = {
      empty = {}
    }
  }

  expect_failures = [var.authorization_rules]
}
