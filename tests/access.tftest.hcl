mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
  workload            = "orders"
  environment         = "dev"
}

run "maps_roles_to_the_built_in_azure_roles" {
  command = plan

  variables {
    role_assignments = {
      sender   = { principal_id = "00000000-0000-0000-0000-000000000001", role = "Sender" }
      receiver = { principal_id = "00000000-0000-0000-0000-000000000002", role = "Receiver" }
      owner    = { principal_id = "00000000-0000-0000-0000-000000000003", role = "Owner" }
    }
  }

  assert {
    condition     = azurerm_role_assignment.this["sender"].role_definition_name == "Azure Service Bus Data Sender"
    error_message = "Sender should map to the Data Sender role."
  }

  assert {
    condition     = azurerm_role_assignment.this["receiver"].role_definition_name == "Azure Service Bus Data Receiver"
    error_message = "Receiver should map to the Data Receiver role."
  }

  assert {
    condition     = azurerm_role_assignment.this["owner"].role_definition_name == "Azure Service Bus Data Owner"
    error_message = "Owner should map to the Data Owner role."
  }
}

run "allows_assignments_scoped_to_a_queue_or_topic" {
  command = plan

  variables {
    queues = { orders = {} }
    topics = { events = {} }
    role_assignments = {
      queue-sender = { principal_id = "00000000-0000-0000-0000-000000000001", role = "Sender", queue = "orders" }
      topic-reader = { principal_id = "00000000-0000-0000-0000-000000000002", role = "Receiver", topic = "events" }
    }
  }

  assert {
    condition     = length(azurerm_role_assignment.this) == 2
    error_message = "Both entity-scoped assignments should be created."
  }
}

run "rejects_an_unknown_role" {
  command = plan

  variables {
    role_assignments = {
      broken = { principal_id = "00000000-0000-0000-0000-000000000001", role = "Admin" }
    }
  }

  expect_failures = [var.role_assignments]
}

run "rejects_an_assignment_targeting_a_queue_and_a_topic" {
  command = plan

  variables {
    queues = { orders = {} }
    topics = { events = {} }
    role_assignments = {
      broken = { principal_id = "00000000-0000-0000-0000-000000000001", role = "Sender", queue = "orders", topic = "events" }
    }
  }

  expect_failures = [var.role_assignments]
}

run "rejects_an_assignment_to_an_undefined_queue" {
  command = plan

  variables {
    role_assignments = {
      app = { principal_id = "00000000-0000-0000-0000-000000000001", role = "Sender", queue = "missing" }
    }
  }

  expect_failures = [azurerm_role_assignment.this["app"]]
}

run "rejects_an_assignment_to_an_undefined_topic" {
  command = plan

  variables {
    role_assignments = {
      app = { principal_id = "00000000-0000-0000-0000-000000000001", role = "Receiver", topic = "missing" }
    }
  }

  expect_failures = [azurerm_role_assignment.this["app"]]
}
