mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
}

run "uses_the_explicit_name" {
  command = plan

  variables {
    name = "sb-orders-dev"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.name == "sb-orders-dev"
    error_message = "An explicit name should be used as given."
  }
}

run "builds_the_name_from_its_parts" {
  command = plan

  variables {
    workload    = "orders"
    environment = "dev"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.name == "sb-orders-dev"
    error_message = "The generated name should be <prefix>-<workload>-<environment>."
  }
}

run "skips_parts_that_are_not_set" {
  command = plan

  variables {
    workload    = "orders"
    name_suffix = "001"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.name == "sb-orders-001"
    error_message = "Unset naming parts should be left out of the generated name."
  }
}

run "honours_a_custom_prefix" {
  command = plan

  variables {
    name_prefix = "svcbus"
    workload    = "orders"
    environment = "prod"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.name == "svcbus-orders-prod"
    error_message = "The prefix should be configurable."
  }
}

run "explicit_name_wins_over_the_naming_parts" {
  command = plan

  variables {
    name        = "custom-namespace"
    workload    = "orders"
    environment = "dev"
  }

  assert {
    condition     = azurerm_servicebus_namespace.this.name == "custom-namespace"
    error_message = "The naming parts should be ignored when a name is set."
  }
}

run "rejects_a_name_that_starts_with_a_digit" {
  command = plan

  variables {
    name = "1orders-dev"
  }

  expect_failures = [var.name]
}

run "rejects_a_name_with_a_reserved_suffix" {
  command = plan

  variables {
    name = "orders-dev-sb"
  }

  expect_failures = [var.name]
}

run "rejects_a_name_that_is_too_short" {
  command = plan

  variables {
    name = "sb-a"
  }

  expect_failures = [var.name]
}

run "rejects_a_generated_name_that_is_too_short" {
  command = plan

  variables {
    workload = "a"
  }

  expect_failures = [azurerm_servicebus_namespace.this]
}

run "requires_a_name_or_a_workload" {
  command = plan

  expect_failures = [azurerm_servicebus_namespace.this]
}
