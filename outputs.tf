output "namespace_id" {
  description = "Resource ID of the Service Bus namespace."
  value       = azurerm_servicebus_namespace.this.id
}

output "namespace_name" {
  description = "Name of the Service Bus namespace."
  value       = azurerm_servicebus_namespace.this.name
}

output "namespace_endpoint" {
  description = "URL clients use to reach the namespace."
  value       = azurerm_servicebus_namespace.this.endpoint
}

output "identity_principal_id" {
  description = "Principal ID of the namespace's system-assigned identity, or null when none is configured."
  value       = try(azurerm_servicebus_namespace.this.identity[0].principal_id, null)
}

output "queue_ids" {
  description = "Resource IDs of the queues, keyed by queue name."
  value       = { for name, queue in azurerm_servicebus_queue.this : name => queue.id }
}

output "topic_ids" {
  description = "Resource IDs of the topics, keyed by topic name."
  value       = { for name, topic in azurerm_servicebus_topic.this : name => topic.id }
}

output "subscription_ids" {
  description = "Resource IDs of the subscriptions, keyed by \"<topic>/<subscription>\"."
  value       = { for key, subscription in azurerm_servicebus_subscription.this : key => subscription.id }
}

output "authorization_rule_connection_strings" {
  description = "Primary and secondary connection strings of the SAS authorization rules, keyed by \"namespace/<rule>\", \"queue/<queue>/<rule>\" or \"topic/<topic>/<rule>\". Empty unless local_auth_enabled is true and rules are defined."
  sensitive   = true
  value = merge(
    {
      for name, rule in azurerm_servicebus_namespace_authorization_rule.this : "namespace/${name}" => {
        primary   = rule.primary_connection_string
        secondary = rule.secondary_connection_string
      }
    },
    {
      for key, rule in azurerm_servicebus_queue_authorization_rule.this : "queue/${key}" => {
        primary   = rule.primary_connection_string
        secondary = rule.secondary_connection_string
      }
    },
    {
      for key, rule in azurerm_servicebus_topic_authorization_rule.this : "topic/${key}" => {
        primary   = rule.primary_connection_string
        secondary = rule.secondary_connection_string
      }
    }
  )
}
