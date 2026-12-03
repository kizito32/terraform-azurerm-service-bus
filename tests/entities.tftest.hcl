mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
  workload            = "orders"
  environment         = "dev"
}

run "queues_dead_letter_expired_messages_by_default" {
  command = plan

  variables {
    queues = { orders = {} }
  }

  assert {
    condition     = azurerm_servicebus_queue.this["orders"].dead_lettering_on_message_expiration == true
    error_message = "Expired messages should be dead-lettered by default."
  }
}

run "queues_apply_the_settings_they_are_given" {
  command = plan

  variables {
    queues = {
      orders = {
        lock_duration                        = "PT5M"
        max_delivery_count                   = 5
        requires_session                     = true
        dead_lettering_on_message_expiration = false
        default_message_ttl                  = "P14D"
      }
      payments = {}
    }
  }

  assert {
    condition     = length(azurerm_servicebus_queue.this) == 2
    error_message = "Both queues should be created."
  }

  assert {
    condition = (
      azurerm_servicebus_queue.this["orders"].lock_duration == "PT5M"
      && azurerm_servicebus_queue.this["orders"].max_delivery_count == 5
      && azurerm_servicebus_queue.this["orders"].requires_session == true
      && azurerm_servicebus_queue.this["orders"].dead_lettering_on_message_expiration == false
      && azurerm_servicebus_queue.this["orders"].default_message_ttl == "P14D"
    )
    error_message = "The queue settings should be passed through."
  }
}

run "queues_can_forward_messages" {
  command = plan

  variables {
    queues = {
      incoming  = { forward_to = "processed" }
      processed = {}
    }
  }

  assert {
    condition     = azurerm_servicebus_queue.this["incoming"].forward_to == "processed"
    error_message = "forward_to should be passed through."
  }
}

run "creates_topics_subscriptions_and_rules" {
  command = plan

  variables {
    topics = {
      events = {
        subscriptions = {
          billing = {
            rules = {
              invoices = {
                filter_type = "SqlFilter"
                sql_filter  = "eventType = 'invoice'"
              }
            }
          }
          audit = {
            max_delivery_count = 3
            rules = {
              by-source = {
                filter_type = "CorrelationFilter"
                correlation_filter = {
                  properties = { source = "web" }
                }
              }
            }
          }
        }
      }
      alerts = {}
    }
  }

  assert {
    condition     = length(azurerm_servicebus_topic.this) == 2
    error_message = "Both topics should be created."
  }

  assert {
    condition     = length(azurerm_servicebus_subscription.this) == 2
    error_message = "Both subscriptions should be created."
  }

  assert {
    condition     = length(azurerm_servicebus_subscription_rule.this) == 2
    error_message = "Both rules should be created."
  }

  assert {
    condition     = azurerm_servicebus_subscription.this["events/billing"].max_delivery_count == 10
    error_message = "A subscription should default to 10 deliveries."
  }

  assert {
    condition     = azurerm_servicebus_subscription.this["events/audit"].max_delivery_count == 3
    error_message = "The subscription delivery count should be passed through."
  }

  assert {
    condition     = azurerm_servicebus_subscription.this["events/billing"].dead_lettering_on_filter_evaluation_error == true
    error_message = "Filter errors should be dead-lettered by default."
  }

  assert {
    condition     = azurerm_servicebus_subscription_rule.this["events/billing/invoices"].sql_filter == "eventType = 'invoice'"
    error_message = "The SQL filter should be passed through."
  }

  assert {
    condition     = azurerm_servicebus_subscription_rule.this["events/audit/by-source"].filter_type == "CorrelationFilter"
    error_message = "The correlation rule should be created."
  }
}

run "rejects_an_invalid_queue_name" {
  command = plan

  variables {
    queues = { "-bad" = {} }
  }

  expect_failures = [var.queues]
}

run "rejects_an_invalid_topic_name" {
  command = plan

  variables {
    topics = { "bad name" = {} }
  }

  expect_failures = [var.topics]
}

run "rejects_a_sql_rule_without_a_filter" {
  command = plan

  variables {
    topics = {
      events = {
        subscriptions = {
          billing = {
            rules = {
              broken = { filter_type = "SqlFilter" }
            }
          }
        }
      }
    }
  }

  expect_failures = [var.topics]
}

run "rejects_an_unknown_filter_type" {
  command = plan

  variables {
    topics = {
      events = {
        subscriptions = {
          billing = {
            rules = {
              broken = { filter_type = "MagicFilter", sql_filter = "1=1" }
            }
          }
        }
      }
    }
  }

  expect_failures = [var.topics]
}
