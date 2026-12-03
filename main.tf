locals {
  # Either the explicit name, or "<prefix>-<workload>-<environment>-<suffix>" with unset parts skipped
  composed_name  = join("-", [for part in [var.name_prefix, var.workload, var.environment, var.name_suffix] : part if part != null && part != ""])
  namespace_name = var.name != null ? var.name : local.composed_name

  is_premium = var.sku == "Premium"

  # Whether any SAS authorization rule is requested, at any level
  uses_authorization_rules = (
    length(var.authorization_rules) > 0
    || anytrue([for queue in values(var.queues) : length(queue.authorization_rules) > 0])
    || anytrue([for topic in values(var.topics) : length(topic.authorization_rules) > 0])
  )
}

resource "azurerm_servicebus_namespace" "this" {
  name                = local.namespace_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = var.sku

  # Capacity and partitions only apply to Premium; the other tiers must use 0
  capacity                     = local.is_premium ? coalesce(var.capacity, 1) : 0
  premium_messaging_partitions = local.is_premium ? var.premium_messaging_partitions : null

  minimum_tls_version           = var.minimum_tls_version
  local_auth_enabled            = var.local_auth_enabled
  public_network_access_enabled = var.public_network_access_enabled

  tags = var.tags

  dynamic "identity" {
    for_each = var.identity == null ? [] : [var.identity]

    content {
      type         = identity.value.type
      identity_ids = length(identity.value.identity_ids) > 0 ? identity.value.identity_ids : null
    }
  }

  dynamic "network_rule_set" {
    for_each = var.network_rule_set == null ? [] : [var.network_rule_set]

    content {
      default_action                = network_rule_set.value.default_action
      public_network_access_enabled = network_rule_set.value.public_network_access_enabled
      trusted_services_allowed      = network_rule_set.value.trusted_services_allowed
      ip_rules                      = network_rule_set.value.ip_rules

      dynamic "network_rules" {
        for_each = network_rule_set.value.network_rules

        content {
          subnet_id                            = network_rules.value.subnet_id
          ignore_missing_vnet_service_endpoint = network_rules.value.ignore_missing_vnet_service_endpoint
        }
      }
    }
  }

  lifecycle {
    precondition {
      condition = (
        can(regex("^[A-Za-z][A-Za-z0-9-]{4,48}[A-Za-z0-9]$", local.namespace_name))
        && !endswith(lower(local.namespace_name), "-sb")
        && !endswith(lower(local.namespace_name), "-mgmt")
      )
      error_message = "The namespace name '${local.namespace_name}' is not valid. Set `name`, or set `workload` (and optionally `environment` and `name_suffix`) so the generated name is 6-50 characters, starts with a letter, ends with a letter or number, and does not end with '-sb' or '-mgmt'."
    }

    precondition {
      condition     = var.sku != "Basic" || length(var.topics) == 0
      error_message = "Topics and subscriptions are not available on the Basic tier. Use sku = \"Standard\" or \"Premium\", or remove `topics`."
    }

    precondition {
      condition     = local.is_premium || var.network_rule_set == null
      error_message = "network_rule_set is only supported on the Premium tier."
    }

    precondition {
      condition     = local.is_premium || var.capacity == null
      error_message = "capacity is only valid on the Premium tier."
    }

    precondition {
      condition     = local.is_premium || var.premium_messaging_partitions == null
      error_message = "premium_messaging_partitions is only valid on the Premium tier."
    }

    precondition {
      condition     = var.local_auth_enabled || !local.uses_authorization_rules
      error_message = "SAS authorization rules were requested but local_auth_enabled is false. Set local_auth_enabled = true, or use role_assignments instead."
    }
  }
}
