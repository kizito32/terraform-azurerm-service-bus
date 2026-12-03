locals {
  # Built-in Azure roles for Service Bus data-plane access
  role_names = {
    Sender   = "Azure Service Bus Data Sender"
    Receiver = "Azure Service Bus Data Receiver"
    Owner    = "Azure Service Bus Data Owner"
  }
}

resource "azurerm_role_assignment" "this" {
  for_each = var.role_assignments

  # Namespace-wide unless the assignment names a queue or topic created by this module
  scope = (
    each.value.queue != null ? try(azurerm_servicebus_queue.this[each.value.queue].id, null) :
    each.value.topic != null ? try(azurerm_servicebus_topic.this[each.value.topic].id, null) :
    azurerm_servicebus_namespace.this.id
  )
  role_definition_name = local.role_names[each.value.role]
  principal_id         = each.value.principal_id

  lifecycle {
    precondition {
      condition     = each.value.queue == null ? true : contains(keys(var.queues), each.value.queue)
      error_message = "Role assignment '${each.key}' targets a queue that is not defined in `queues`."
    }

    precondition {
      condition     = each.value.topic == null ? true : contains(keys(var.topics), each.value.topic)
      error_message = "Role assignment '${each.key}' targets a topic that is not defined in `topics`."
    }
  }
}

resource "azurerm_servicebus_namespace_authorization_rule" "this" {
  for_each = var.authorization_rules

  name         = each.key
  namespace_id = azurerm_servicebus_namespace.this.id

  listen = each.value.listen
  send   = each.value.send
  manage = each.value.manage
}
