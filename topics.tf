resource "azurerm_servicebus_topic" "this" {
  for_each = var.topics

  name         = each.key
  namespace_id = azurerm_servicebus_namespace.this.id

  status                                  = each.value.status
  auto_delete_on_idle                     = each.value.auto_delete_on_idle
  default_message_ttl                     = each.value.default_message_ttl
  duplicate_detection_history_time_window = each.value.duplicate_detection_history_time_window
  batched_operations_enabled              = each.value.batched_operations_enabled
  partitioning_enabled                    = each.value.partitioning_enabled
  max_message_size_in_kilobytes           = each.value.max_message_size_in_kilobytes
  max_size_in_megabytes                   = each.value.max_size_in_megabytes
  requires_duplicate_detection            = each.value.requires_duplicate_detection
  support_ordering                        = each.value.support_ordering
}

locals {
  # One entry per topic authorization rule, keyed "<topic>/<rule>"
  topic_authorization_rules = merge([
    for topic_name, topic in var.topics : {
      for rule_name, rule in topic.authorization_rules : "${topic_name}/${rule_name}" => {
        topic  = topic_name
        name   = rule_name
        listen = rule.listen
        send   = rule.send
        manage = rule.manage
      }
    }
  ]...)

  # One entry per subscription, keyed "<topic>/<subscription>"
  subscriptions = merge([
    for topic_name, topic in var.topics : {
      for subscription_name, subscription in topic.subscriptions : "${topic_name}/${subscription_name}" => merge(subscription, {
        topic = topic_name
        name  = subscription_name
      })
    }
  ]...)

  # One entry per subscription rule, keyed "<topic>/<subscription>/<rule>"
  subscription_rules = merge([
    for subscription_key, subscription in local.subscriptions : {
      for rule_name, rule in subscription.rules : "${subscription_key}/${rule_name}" => merge(rule, {
        subscription = subscription_key
        name         = rule_name
      })
    }
  ]...)
}

resource "azurerm_servicebus_topic_authorization_rule" "this" {
  for_each = local.topic_authorization_rules

  name     = each.value.name
  topic_id = azurerm_servicebus_topic.this[each.value.topic].id

  listen = each.value.listen
  send   = each.value.send
  manage = each.value.manage
}

resource "azurerm_servicebus_subscription" "this" {
  for_each = local.subscriptions

  name     = each.value.name
  topic_id = azurerm_servicebus_topic.this[each.value.topic].id

  max_delivery_count                        = each.value.max_delivery_count
  lock_duration                             = each.value.lock_duration
  default_message_ttl                       = each.value.default_message_ttl
  auto_delete_on_idle                       = each.value.auto_delete_on_idle
  dead_lettering_on_message_expiration      = each.value.dead_lettering_on_message_expiration
  dead_lettering_on_filter_evaluation_error = each.value.dead_lettering_on_filter_evaluation_error
  batched_operations_enabled                = each.value.batched_operations_enabled
  requires_session                          = each.value.requires_session
  forward_to                                = each.value.forward_to
  forward_dead_lettered_messages_to         = each.value.forward_dead_lettered_messages_to
  status                                    = each.value.status
}

resource "azurerm_servicebus_subscription_rule" "this" {
  for_each = local.subscription_rules

  name            = each.value.name
  subscription_id = azurerm_servicebus_subscription.this[each.value.subscription].id

  filter_type = each.value.filter_type
  sql_filter  = each.value.sql_filter
  action      = each.value.action

  dynamic "correlation_filter" {
    for_each = each.value.correlation_filter == null ? [] : [each.value.correlation_filter]

    content {
      content_type        = correlation_filter.value.content_type
      correlation_id      = correlation_filter.value.correlation_id
      label               = correlation_filter.value.label
      message_id          = correlation_filter.value.message_id
      reply_to            = correlation_filter.value.reply_to
      reply_to_session_id = correlation_filter.value.reply_to_session_id
      session_id          = correlation_filter.value.session_id
      to                  = correlation_filter.value.to
      properties          = correlation_filter.value.properties
    }
  }
}
