resource "azurerm_servicebus_queue" "this" {
  for_each = var.queues

  name         = each.key
  namespace_id = azurerm_servicebus_namespace.this.id

  lock_duration                           = each.value.lock_duration
  max_size_in_megabytes                   = each.value.max_size_in_megabytes
  max_message_size_in_kilobytes           = each.value.max_message_size_in_kilobytes
  max_delivery_count                      = each.value.max_delivery_count
  default_message_ttl                     = each.value.default_message_ttl
  auto_delete_on_idle                     = each.value.auto_delete_on_idle
  duplicate_detection_history_time_window = each.value.duplicate_detection_history_time_window
  requires_duplicate_detection            = each.value.requires_duplicate_detection
  requires_session                        = each.value.requires_session
  dead_lettering_on_message_expiration    = each.value.dead_lettering_on_message_expiration
  partitioning_enabled                    = each.value.partitioning_enabled
  batched_operations_enabled              = each.value.batched_operations_enabled
  forward_to                              = each.value.forward_to
  forward_dead_lettered_messages_to       = each.value.forward_dead_lettered_messages_to
  status                                  = each.value.status
}

locals {
  # One entry per queue authorization rule, keyed "<queue>/<rule>"
  queue_authorization_rules = merge([
    for queue_name, queue in var.queues : {
      for rule_name, rule in queue.authorization_rules : "${queue_name}/${rule_name}" => {
        queue  = queue_name
        name   = rule_name
        listen = rule.listen
        send   = rule.send
        manage = rule.manage
      }
    }
  ]...)
}

resource "azurerm_servicebus_queue_authorization_rule" "this" {
  for_each = local.queue_authorization_rules

  name     = each.value.name
  queue_id = azurerm_servicebus_queue.this[each.value.queue].id

  listen = each.value.listen
  send   = each.value.send
  manage = each.value.manage
}
