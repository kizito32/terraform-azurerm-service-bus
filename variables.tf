###############################################################################
# Placement
###############################################################################

variable "resource_group_name" {
  description = "Name of the existing resource group the namespace is created in."
  type        = string
}

variable "location" {
  description = "Azure region for the namespace, for example `westeurope`."
  type        = string
}

###############################################################################
# Naming
###############################################################################

variable "name" {
  description = <<-EOT
    Explicit name for the Service Bus namespace. When set, the naming inputs below are ignored.
    Must be 6 to 50 characters (letters, numbers and hyphens), start with a letter, end with a
    letter or number, and must not end with `-sb` or `-mgmt`.
  EOT
  type        = string
  default     = null

  validation {
    # A conditional rather than ||, because older Terraform versions evaluate both sides
    condition = var.name == null ? true : (
      can(regex("^[A-Za-z][A-Za-z0-9-]{4,48}[A-Za-z0-9]$", var.name))
      && !endswith(lower(var.name), "-sb")
      && !endswith(lower(var.name), "-mgmt")
    )
    error_message = "name must be 6-50 characters (letters, numbers, hyphens), start with a letter, end with a letter or number, and not end with '-sb' or '-mgmt'."
  }
}

variable "name_prefix" {
  description = "First part of the generated namespace name (used only when `name` is not set)."
  type        = string
  default     = "sb"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]+$", var.name_prefix))
    error_message = "name_prefix may contain only letters, numbers and hyphens."
  }
}

variable "workload" {
  description = "Workload or application name used in the generated namespace name, for example `orders`."
  type        = string
  default     = null

  validation {
    condition     = var.workload == null || can(regex("^[A-Za-z0-9-]+$", var.workload))
    error_message = "workload may contain only letters, numbers and hyphens."
  }
}

variable "environment" {
  description = "Environment used in the generated namespace name, for example `dev` or `prod`."
  type        = string
  default     = null

  validation {
    condition     = var.environment == null || can(regex("^[A-Za-z0-9-]+$", var.environment))
    error_message = "environment may contain only letters, numbers and hyphens."
  }
}

variable "name_suffix" {
  description = "Optional last part of the generated namespace name, for example an instance number such as `001`."
  type        = string
  default     = null

  validation {
    condition     = var.name_suffix == null || can(regex("^[A-Za-z0-9-]+$", var.name_suffix))
    error_message = "name_suffix may contain only letters, numbers and hyphens."
  }
}

###############################################################################
# Namespace
###############################################################################

variable "sku" {
  description = "Namespace tier: `Basic` (queues only), `Standard` (queues and topics) or `Premium` (dedicated capacity, network rules, larger messages)."
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku)
    error_message = "sku must be one of: Basic, Standard, Premium."
  }
}

variable "capacity" {
  description = "Messaging units for a `Premium` namespace (1, 2, 4, 8 or 16). Defaults to 1. Not valid for other tiers."
  type        = number
  default     = null

  validation {
    condition     = var.capacity == null ? true : contains([1, 2, 4, 8, 16], var.capacity)
    error_message = "capacity must be one of: 1, 2, 4, 8, 16."
  }
}

variable "premium_messaging_partitions" {
  description = "Number of messaging partitions (0, 1, 2 or 4). Only valid for a `Premium` namespace and cannot be changed after creation."
  type        = number
  default     = null

  validation {
    condition     = var.premium_messaging_partitions == null ? true : contains([0, 1, 2, 4], var.premium_messaging_partitions)
    error_message = "premium_messaging_partitions must be one of: 0, 1, 2, 4."
  }
}

variable "minimum_tls_version" {
  description = "Minimum TLS version accepted by the namespace. Only `1.2` is accepted: earlier versions are retired, and the released azurerm provider does not accept `1.3` yet."
  type        = string
  default     = "1.2"

  validation {
    condition     = var.minimum_tls_version == "1.2"
    error_message = "minimum_tls_version must be \"1.2\". Earlier versions are retired, and the azurerm provider does not accept 1.3 yet."
  }
}

variable "local_auth_enabled" {
  description = <<-EOT
    Whether Shared Access Signature (SAS) keys can be used to access the namespace. Disabled by
    default so that access goes through Microsoft Entra ID and `role_assignments`. Enable it only
    for clients that cannot use Entra ID; it is required for any `authorization_rules`.
  EOT
  type        = bool
  default     = false
}

variable "public_network_access_enabled" {
  description = "Whether the namespace is reachable over the public network. See `network_rule_set` to restrict it (Premium only)."
  type        = bool
  default     = true
}

variable "identity" {
  description = "Managed identity for the namespace. `type` is `SystemAssigned`, `UserAssigned` or `SystemAssigned, UserAssigned`; `identity_ids` is required for the user-assigned types."
  type = object({
    type         = string
    identity_ids = optional(list(string), [])
  })
  default = null

  validation {
    condition = var.identity == null ? true : (
      contains(["SystemAssigned", "UserAssigned", "SystemAssigned, UserAssigned"], var.identity.type)
      && (var.identity.type == "SystemAssigned" || length(var.identity.identity_ids) > 0)
    )
    error_message = "identity.type must be SystemAssigned, UserAssigned or 'SystemAssigned, UserAssigned', and identity_ids is required when a user-assigned identity is used."
  }
}

variable "network_rule_set" {
  description = "Firewall and virtual network rules for the namespace. Premium only."
  type = object({
    default_action                = optional(string, "Deny")
    public_network_access_enabled = optional(bool, true)
    trusted_services_allowed      = optional(bool, true)
    ip_rules                      = optional(list(string), [])
    network_rules = optional(list(object({
      subnet_id                            = string
      ignore_missing_vnet_service_endpoint = optional(bool, false)
    })), [])
  })
  default = null

  validation {
    condition     = var.network_rule_set == null ? true : contains(["Allow", "Deny"], var.network_rule_set.default_action)
    error_message = "network_rule_set.default_action must be Allow or Deny."
  }
}

###############################################################################
# Queues
###############################################################################

variable "queues" {
  description = <<-EOT
    Queues to create, keyed by queue name. Every attribute is optional; unset attributes use the
    Azure defaults, except `dead_lettering_on_message_expiration`, which is on by default so expired
    messages are kept for inspection instead of being silently dropped. Durations are ISO 8601,
    for example `PT5M` or `P14D`. `authorization_rules` creates SAS rules and needs `local_auth_enabled`.
  EOT
  type = map(object({
    lock_duration                           = optional(string)
    max_size_in_megabytes                   = optional(number)
    max_message_size_in_kilobytes           = optional(number)
    max_delivery_count                      = optional(number)
    default_message_ttl                     = optional(string)
    auto_delete_on_idle                     = optional(string)
    duplicate_detection_history_time_window = optional(string)
    requires_duplicate_detection            = optional(bool)
    requires_session                        = optional(bool)
    dead_lettering_on_message_expiration    = optional(bool, true)
    partitioning_enabled                    = optional(bool)
    batched_operations_enabled              = optional(bool)
    forward_to                              = optional(string)
    forward_dead_lettered_messages_to       = optional(string)
    status                                  = optional(string)
    authorization_rules = optional(map(object({
      listen = optional(bool, false)
      send   = optional(bool, false)
      manage = optional(bool, false)
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.queues) : can(regex("^[A-Za-z0-9]([A-Za-z0-9._/-]{0,258}[A-Za-z0-9])?$", name))])
    error_message = "Queue names may contain letters, numbers, periods, hyphens, underscores and slashes, must start and end with a letter or number, and can be at most 260 characters."
  }

  validation {
    condition = alltrue(flatten([
      for queue in values(var.queues) : [
        for rule in values(queue.authorization_rules) : (rule.listen || rule.send || rule.manage) && (!rule.manage || (rule.listen && rule.send))
      ]
    ]))
    error_message = "Each queue authorization rule needs at least one of listen, send or manage, and manage also requires listen and send."
  }
}

###############################################################################
# Topics, subscriptions and rules
###############################################################################

variable "topics" {
  description = <<-EOT
    Topics to create, keyed by topic name, each with its own subscriptions. Every attribute is
    optional; unset attributes use the Azure defaults, except `dead_lettering_on_message_expiration`
    and `dead_lettering_on_filter_evaluation_error`, which are on by default. Topics need a
    `Standard` or `Premium` namespace. Subscription `rules` filter which messages a subscription
    receives: a `SqlFilter` needs `sql_filter`, a `CorrelationFilter` needs `correlation_filter`.
  EOT
  type = map(object({
    status                                  = optional(string)
    auto_delete_on_idle                     = optional(string)
    default_message_ttl                     = optional(string)
    duplicate_detection_history_time_window = optional(string)
    batched_operations_enabled              = optional(bool)
    partitioning_enabled                    = optional(bool)
    max_message_size_in_kilobytes           = optional(number)
    max_size_in_megabytes                   = optional(number)
    requires_duplicate_detection            = optional(bool)
    support_ordering                        = optional(bool)
    authorization_rules = optional(map(object({
      listen = optional(bool, false)
      send   = optional(bool, false)
      manage = optional(bool, false)
    })), {})
    subscriptions = optional(map(object({
      max_delivery_count                        = optional(number, 10)
      lock_duration                             = optional(string)
      default_message_ttl                       = optional(string)
      auto_delete_on_idle                       = optional(string)
      dead_lettering_on_message_expiration      = optional(bool, true)
      dead_lettering_on_filter_evaluation_error = optional(bool, true)
      batched_operations_enabled                = optional(bool)
      requires_session                          = optional(bool)
      forward_to                                = optional(string)
      forward_dead_lettered_messages_to         = optional(string)
      status                                    = optional(string)
      rules = optional(map(object({
        filter_type = string
        sql_filter  = optional(string)
        action      = optional(string)
        correlation_filter = optional(object({
          content_type        = optional(string)
          correlation_id      = optional(string)
          label               = optional(string)
          message_id          = optional(string)
          reply_to            = optional(string)
          reply_to_session_id = optional(string)
          session_id          = optional(string)
          to                  = optional(string)
          properties          = optional(map(string))
        }))
      })), {})
    })), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.topics) : can(regex("^[A-Za-z0-9]([A-Za-z0-9._/-]{0,258}[A-Za-z0-9])?$", name))])
    error_message = "Topic names may contain letters, numbers, periods, hyphens, underscores and slashes, must start and end with a letter or number, and can be at most 260 characters."
  }

  validation {
    condition = alltrue(flatten([
      for topic in values(var.topics) : [
        for name in keys(topic.subscriptions) : can(regex("^[A-Za-z0-9]([A-Za-z0-9._/-]{0,48}[A-Za-z0-9])?$", name))
      ]
    ]))
    error_message = "Subscription names may contain letters, numbers, periods, hyphens, underscores and slashes, must start and end with a letter or number, and can be at most 50 characters."
  }

  validation {
    condition = alltrue(flatten([
      for topic in values(var.topics) : [
        for subscription in values(topic.subscriptions) : [
          for rule in values(subscription.rules) : (
            (rule.filter_type == "SqlFilter" && rule.sql_filter != null) ||
            (rule.filter_type == "CorrelationFilter" && rule.correlation_filter != null)
          )
        ]
      ]
    ]))
    error_message = "Each subscription rule needs filter_type SqlFilter with sql_filter set, or filter_type CorrelationFilter with correlation_filter set."
  }

  validation {
    condition = alltrue(flatten([
      for topic in values(var.topics) : [
        for rule in values(topic.authorization_rules) : (rule.listen || rule.send || rule.manage) && (!rule.manage || (rule.listen && rule.send))
      ]
    ]))
    error_message = "Each topic authorization rule needs at least one of listen, send or manage, and manage also requires listen and send."
  }
}

###############################################################################
# Access
###############################################################################

variable "role_assignments" {
  description = <<-EOT
    Microsoft Entra ID role assignments, keyed by a name you choose. `role` is `Sender`, `Receiver`
    or `Owner` (the built-in "Azure Service Bus Data ..." roles). The assignment applies to the whole
    namespace, or to a single entity when `queue` or `topic` names one created by this module.
  EOT
  type = map(object({
    principal_id = string
    role         = string
    queue        = optional(string)
    topic        = optional(string)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for assignment in values(var.role_assignments) : contains(["Sender", "Receiver", "Owner"], assignment.role)])
    error_message = "role must be one of: Sender, Receiver, Owner."
  }

  validation {
    condition     = alltrue([for assignment in values(var.role_assignments) : assignment.queue == null || assignment.topic == null])
    error_message = "A role assignment can target a queue or a topic, not both."
  }
}

variable "authorization_rules" {
  description = "Namespace-level SAS authorization rules, keyed by rule name. Requires `local_auth_enabled = true`. Prefer `role_assignments`."
  type = map(object({
    listen = optional(bool, false)
    send   = optional(bool, false)
    manage = optional(bool, false)
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for rule in values(var.authorization_rules) : (rule.listen || rule.send || rule.manage) && (!rule.manage || (rule.listen && rule.send))])
    error_message = "Each authorization rule needs at least one of listen, send or manage, and manage also requires listen and send."
  }
}

###############################################################################
# Monitoring and tags
###############################################################################

variable "log_analytics_workspace_id" {
  description = "ID of a Log Analytics workspace. When set, the namespace's logs and metrics are sent there."
  type        = string
  default     = null
}

variable "diagnostic_setting_name" {
  description = "Name of the diagnostic setting created when `log_analytics_workspace_id` is set."
  type        = string
  default     = "send-to-log-analytics"
}

variable "diagnostic_log_category_groups" {
  description = "Log category groups to send to Log Analytics, for example `allLogs` or `audit`."
  type        = list(string)
  default     = ["allLogs"]
  nullable    = false
}

variable "tags" {
  description = "Tags applied to the namespace."
  type        = map(string)
  default     = {}
  nullable    = false
}
