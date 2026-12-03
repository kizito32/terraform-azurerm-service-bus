# terraform-azurerm-service-bus

[![CI](https://github.com/kizito32/terraform-azurerm-service-bus/actions/workflows/ci.yml/badge.svg)](https://github.com/kizito32/terraform-azurerm-service-bus/actions/workflows/ci.yml)
![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A5%201.7-7b42bc)
![AzureRM](https://img.shields.io/badge/azurerm-4.x-0078d4)
![License: MIT](https://img.shields.io/badge/License-MIT-lightgrey)

A secure-by-default Terraform module for **Azure Service Bus**. It creates a namespace with its queues, topics, subscriptions and filter rules, grants access through Microsoft Entra ID roles, and can send logs and metrics to Log Analytics.

You describe what you need as simple maps, and the module takes care of the wiring, the safe defaults and the validation, so mistakes show up when you run `terraform plan` instead of halfway through a deployment.

## In plain English

Azure Service Bus is a **post office for software**. One application drops off a message ("order #42 was placed") and another picks it up later, even if it was busy or offline when the message arrived.

- A **queue** is a single mailbox: each message is collected by one reader.
- A **topic** is a notice board: every **subscription** gets its own copy, and a **filter** lets a subscription ask only for the messages it cares about (for example, only invoices).
- A **namespace** is the building that holds all the mailboxes and notice boards.

Setting these up by hand in the Azure portal is slow and easy to get subtly wrong. This module lets a team describe the whole thing in a few lines of code, with safe settings by default, and then create the same setup identically in every environment.

## Features

- **Secure defaults:** TLS 1.2 minimum, and shared access keys switched **off**, so access is controlled through Microsoft Entra ID.
- **Role-based access:** grant `Sender`, `Receiver` or `Owner` to any identity, for the whole namespace or for a single queue or topic.
- **Queues, topics, subscriptions and filter rules** from plain maps, including SQL and correlation filters, forwarding and dead-lettering.
- **Dead-lettering on by default** for expired messages and filter errors, so nothing is silently dropped.
- **Early validation:** names, tiers, filters and permissions are checked at plan time, with clear messages.
- **A naming helper** that builds namespace names from workload and environment, or lets you set one explicitly.
- **Optional extras:** Premium capacity and partitions, firewall and virtual network rules, managed identity, SAS rules for legacy clients, and diagnostics to Log Analytics.
- **Tested:** a test suite that runs without an Azure account, plus linting, a security scan and formatting checks on every change.

## How it fits together

```mermaid
flowchart TD
    NS[Service Bus namespace] --> Q[Queues]
    NS --> T[Topics]
    T --> S[Subscriptions]
    S --> R[Filter rules]
    NS --> RBAC[Role assignments]
    NS -.-> SAS[SAS authorization rules - optional]
    NS -.-> D[Diagnostic setting - optional]
    Q -.-> SAS
    T -.-> SAS
```

## Quick start

```hcl
module "service_bus" {
  source = "github.com/kizito32/terraform-azurerm-service-bus?ref=v1.0.0"

  resource_group_name = azurerm_resource_group.main.name
  location            = azurerm_resource_group.main.location

  # Becomes the namespace name "sb-orders-dev"
  workload    = "orders"
  environment = "dev"

  queues = {
    orders = {
      max_delivery_count  = 5
      default_message_ttl = "P1D"
    }
  }

  topics = {
    order-events = {
      subscriptions = {
        billing  = {}
        shipping = {}
      }
    }
  }

  role_assignments = {
    order-api = { principal_id = var.api_identity_object_id, role = "Sender" }
  }
}
```

Run `terraform init`, then `terraform plan`. The `azurerm` provider needs a subscription, for example `export ARM_SUBSCRIPTION_ID=...`.

## Examples

| Example | Shows |
|---|---|
| [`examples/basic`](examples/basic) | The smallest useful setup: one queue, one topic with two subscriptions, and role-based access. No secrets. |
| [`examples/complete`](examples/complete) | A Premium namespace with a firewall, managed identity, filtered subscriptions, forwarding of failed messages, entity-scoped roles and diagnostics. |
| [`examples/shared-access-keys`](examples/shared-access-keys) | Least-privilege SAS keys for a legacy client that cannot use Entra ID. |

## Design decisions

### Secure by default

| Setting | Default | Why |
|---|---|---|
| `minimum_tls_version` | `1.2` | Older TLS versions are retired. 1.2 is the only value accepted today, because the released provider does not accept 1.3 yet. |
| `local_auth_enabled` | `false` | Shared access keys are long-lived secrets that are hard to rotate and audit. Entra ID identities are not. |
| `dead_lettering_on_message_expiration` | `true` | Expired messages are kept for inspection instead of vanishing. |
| `dead_lettering_on_filter_evaluation_error` | `true` | A broken filter does not silently drop messages. |
| Connection-string outputs | `sensitive` | They are secrets and stay out of plan output. |

`public_network_access_enabled` defaults to `true` because restricting it needs the Premium tier and details of your network. Use `network_rule_set` to lock it down.

### Role-based access first

Access is granted with `role_assignments`, which maps to the built-in "Azure Service Bus Data Sender / Receiver / Owner" roles. SAS rules (`authorization_rules`) are available but need `local_auth_enabled = true`, and the module **refuses to plan** if you ask for rules while keys are disabled, rather than creating rules that cannot be used.

### Validation with useful messages

Checks that need only one input are `validation` blocks on that variable. Rules that depend on several inputs are `precondition`s, so they fail with a message that says what to change:

- topics on a Basic namespace
- network rules, capacity or partitions on a non-Premium namespace
- SAS rules while shared access keys are off
- a role assignment aimed at a queue or topic that does not exist
- an invalid namespace name

### Naming

Set `name` for full control, or let the module build `<name_prefix>-<workload>-<environment>-<name_suffix>`. Parts you leave unset are skipped, so `workload = "orders"` with `name_suffix = "001"` gives `sb-orders-001`. The result is checked against Azure's rules: 6 to 50 characters, starts with a letter, ends with a letter or number, no `-sb` or `-mgmt` suffix.

### Maps, not lists

Queues, topics, subscriptions, rules and role assignments are all **maps keyed by name**. Adding or removing one entry never re-creates the others, which a list indexed by position would do. Subscriptions and rules use composite keys such as `order-events/billing`.

### Out of scope for now

Private endpoints, customer-managed keys, geo-disaster-recovery pairing and the Premium-only entity settings are not wrapped yet. See [Roadmap](#roadmap).

## Testing

```bash
terraform init -backend=false
terraform test
```

The tests use Terraform's built-in test framework with a **mocked `azurerm` provider**, so they run in seconds with no Azure account, credentials or cost. They check the module's own logic.

| Test file | What it checks |
|---|---|
| [`naming`](tests/naming.tftest.hcl) | Explicit and generated names, skipped parts, and rejection of invalid or reserved names |
| [`security`](tests/security.tftest.hcl) | Secure defaults, TLS versions, and SAS rules being refused while keys are disabled |
| [`skus`](tests/skus.tftest.hcl) | Tier rules for capacity, partitions, topics and network rules, and managed identity |
| [`entities`](tests/entities.tftest.hcl) | Queue, topic, subscription and rule creation, defaults, forwarding, and filter validation |
| [`access`](tests/access.tftest.hcl) | Role mapping, entity-scoped assignments, and rejection of unknown roles or targets |
| [`diagnostics`](tests/diagnostics.tftest.hcl) | The diagnostic setting only appears when a workspace is given |
| [`outputs`](tests/outputs.tftest.hcl) | Exported IDs, and connection strings only when SAS rules exist |

Because the provider is mocked, these tests prove the module wires things correctly. They do not prove that Azure accepts a given combination. That needs a deployment against a real subscription (see [Roadmap](#roadmap)).

## Continuous integration

Every push and pull request runs [`ci.yml`](.github/workflows/ci.yml):

| Job | What it does |
|---|---|
| **Format** | `terraform fmt -check`, and uploads a patch if anything needs fixing |
| **Validate** | `terraform validate` on the module and every example, on the oldest supported Terraform (1.7) and the latest |
| **Test** | `terraform test`, on the same two versions |
| **Lint** | TFLint with the Terraform and AzureRM rulesets |
| **Docs** | Confirms the inputs and outputs tables below match the code |
| **Security scan** | Trivy checks the configuration for misconfigurations |

## Requirements

Terraform 1.7 or later and the `azurerm` provider 4.x. The reference tables below are generated from the code by [terraform-docs](https://terraform-docs.io), and CI fails if they go out of date.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.7.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 4.0, < 5.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 4.0, < 5.0 |

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_monitor_diagnostic_setting.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/monitor_diagnostic_setting) | resource |
| [azurerm_role_assignment.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_servicebus_namespace.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_namespace) | resource |
| [azurerm_servicebus_namespace_authorization_rule.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_namespace_authorization_rule) | resource |
| [azurerm_servicebus_queue.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_queue) | resource |
| [azurerm_servicebus_queue_authorization_rule.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_queue_authorization_rule) | resource |
| [azurerm_servicebus_subscription.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_subscription) | resource |
| [azurerm_servicebus_subscription_rule.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_subscription_rule) | resource |
| [azurerm_servicebus_topic.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_topic) | resource |
| [azurerm_servicebus_topic_authorization_rule.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/servicebus_topic_authorization_rule) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the namespace, for example `westeurope`. | `string` | n/a | yes |
| <a name="input_resource_group_name"></a> [resource\_group\_name](#input\_resource\_group\_name) | Name of the existing resource group the namespace is created in. | `string` | n/a | yes |
| <a name="input_authorization_rules"></a> [authorization\_rules](#input\_authorization\_rules) | Namespace-level SAS authorization rules, keyed by rule name. Requires `local_auth_enabled = true`. Prefer `role_assignments`. | <pre>map(object({<br/>    listen = optional(bool, false)<br/>    send   = optional(bool, false)<br/>    manage = optional(bool, false)<br/>  }))</pre> | `{}` | no |
| <a name="input_capacity"></a> [capacity](#input\_capacity) | Messaging units for a `Premium` namespace (1, 2, 4, 8 or 16). Defaults to 1. Not valid for other tiers. | `number` | `null` | no |
| <a name="input_diagnostic_log_category_groups"></a> [diagnostic\_log\_category\_groups](#input\_diagnostic\_log\_category\_groups) | Log category groups to send to Log Analytics, for example `allLogs` or `audit`. | `list(string)` | <pre>[<br/>  "allLogs"<br/>]</pre> | no |
| <a name="input_diagnostic_setting_name"></a> [diagnostic\_setting\_name](#input\_diagnostic\_setting\_name) | Name of the diagnostic setting created when `log_analytics_workspace_id` is set. | `string` | `"send-to-log-analytics"` | no |
| <a name="input_environment"></a> [environment](#input\_environment) | Environment used in the generated namespace name, for example `dev` or `prod`. | `string` | `null` | no |
| <a name="input_identity"></a> [identity](#input\_identity) | Managed identity for the namespace. `type` is `SystemAssigned`, `UserAssigned` or `SystemAssigned, UserAssigned`; `identity_ids` is required for the user-assigned types. | <pre>object({<br/>    type         = string<br/>    identity_ids = optional(list(string), [])<br/>  })</pre> | `null` | no |
| <a name="input_local_auth_enabled"></a> [local\_auth\_enabled](#input\_local\_auth\_enabled) | Whether Shared Access Signature (SAS) keys can be used to access the namespace. Disabled by<br/>default so that access goes through Microsoft Entra ID and `role_assignments`. Enable it only<br/>for clients that cannot use Entra ID; it is required for any `authorization_rules`. | `bool` | `false` | no |
| <a name="input_log_analytics_workspace_id"></a> [log\_analytics\_workspace\_id](#input\_log\_analytics\_workspace\_id) | ID of a Log Analytics workspace. When set, the namespace's logs and metrics are sent there. | `string` | `null` | no |
| <a name="input_minimum_tls_version"></a> [minimum\_tls\_version](#input\_minimum\_tls\_version) | Minimum TLS version accepted by the namespace. Only `1.2` is accepted: earlier versions are retired, and the released azurerm provider does not accept `1.3` yet. | `string` | `"1.2"` | no |
| <a name="input_name"></a> [name](#input\_name) | Explicit name for the Service Bus namespace. When set, the naming inputs below are ignored.<br/>Must be 6 to 50 characters (letters, numbers and hyphens), start with a letter, end with a<br/>letter or number, and must not end with `-sb` or `-mgmt`. | `string` | `null` | no |
| <a name="input_name_prefix"></a> [name\_prefix](#input\_name\_prefix) | First part of the generated namespace name (used only when `name` is not set). | `string` | `"sb"` | no |
| <a name="input_name_suffix"></a> [name\_suffix](#input\_name\_suffix) | Optional last part of the generated namespace name, for example an instance number such as `001`. | `string` | `null` | no |
| <a name="input_network_rule_set"></a> [network\_rule\_set](#input\_network\_rule\_set) | Firewall and virtual network rules for the namespace. Premium only. | <pre>object({<br/>    default_action                = optional(string, "Deny")<br/>    public_network_access_enabled = optional(bool, true)<br/>    trusted_services_allowed      = optional(bool, true)<br/>    ip_rules                      = optional(list(string), [])<br/>    network_rules = optional(list(object({<br/>      subnet_id                            = string<br/>      ignore_missing_vnet_service_endpoint = optional(bool, false)<br/>    })), [])<br/>  })</pre> | `null` | no |
| <a name="input_premium_messaging_partitions"></a> [premium\_messaging\_partitions](#input\_premium\_messaging\_partitions) | Number of messaging partitions (0, 1, 2 or 4). Only valid for a `Premium` namespace and cannot be changed after creation. | `number` | `null` | no |
| <a name="input_public_network_access_enabled"></a> [public\_network\_access\_enabled](#input\_public\_network\_access\_enabled) | Whether the namespace is reachable over the public network. See `network_rule_set` to restrict it (Premium only). | `bool` | `true` | no |
| <a name="input_queues"></a> [queues](#input\_queues) | Queues to create, keyed by queue name. Every attribute is optional; unset attributes use the<br/>Azure defaults, except `dead_lettering_on_message_expiration`, which is on by default so expired<br/>messages are kept for inspection instead of being silently dropped. Durations are ISO 8601,<br/>for example `PT5M` or `P14D`. `authorization_rules` creates SAS rules and needs `local_auth_enabled`. | <pre>map(object({<br/>    lock_duration                           = optional(string)<br/>    max_size_in_megabytes                   = optional(number)<br/>    max_message_size_in_kilobytes           = optional(number)<br/>    max_delivery_count                      = optional(number)<br/>    default_message_ttl                     = optional(string)<br/>    auto_delete_on_idle                     = optional(string)<br/>    duplicate_detection_history_time_window = optional(string)<br/>    requires_duplicate_detection            = optional(bool)<br/>    requires_session                        = optional(bool)<br/>    dead_lettering_on_message_expiration    = optional(bool, true)<br/>    partitioning_enabled                    = optional(bool)<br/>    batched_operations_enabled              = optional(bool)<br/>    forward_to                              = optional(string)<br/>    forward_dead_lettered_messages_to       = optional(string)<br/>    status                                  = optional(string)<br/>    authorization_rules = optional(map(object({<br/>      listen = optional(bool, false)<br/>      send   = optional(bool, false)<br/>      manage = optional(bool, false)<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_role_assignments"></a> [role\_assignments](#input\_role\_assignments) | Microsoft Entra ID role assignments, keyed by a name you choose. `role` is `Sender`, `Receiver`<br/>or `Owner` (the built-in "Azure Service Bus Data ..." roles). The assignment applies to the whole<br/>namespace, or to a single entity when `queue` or `topic` names one created by this module. | <pre>map(object({<br/>    principal_id = string<br/>    role         = string<br/>    queue        = optional(string)<br/>    topic        = optional(string)<br/>  }))</pre> | `{}` | no |
| <a name="input_sku"></a> [sku](#input\_sku) | Namespace tier: `Basic` (queues only), `Standard` (queues and topics) or `Premium` (dedicated capacity, network rules, larger messages). | `string` | `"Standard"` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to the namespace. | `map(string)` | `{}` | no |
| <a name="input_topics"></a> [topics](#input\_topics) | Topics to create, keyed by topic name, each with its own subscriptions. Every attribute is<br/>optional; unset attributes use the Azure defaults, except `dead_lettering_on_message_expiration`<br/>and `dead_lettering_on_filter_evaluation_error`, which are on by default. Topics need a<br/>`Standard` or `Premium` namespace. Subscription `rules` filter which messages a subscription<br/>receives: a `SqlFilter` needs `sql_filter`, a `CorrelationFilter` needs `correlation_filter`. | <pre>map(object({<br/>    status                                  = optional(string)<br/>    auto_delete_on_idle                     = optional(string)<br/>    default_message_ttl                     = optional(string)<br/>    duplicate_detection_history_time_window = optional(string)<br/>    batched_operations_enabled              = optional(bool)<br/>    partitioning_enabled                    = optional(bool)<br/>    max_message_size_in_kilobytes           = optional(number)<br/>    max_size_in_megabytes                   = optional(number)<br/>    requires_duplicate_detection            = optional(bool)<br/>    support_ordering                        = optional(bool)<br/>    authorization_rules = optional(map(object({<br/>      listen = optional(bool, false)<br/>      send   = optional(bool, false)<br/>      manage = optional(bool, false)<br/>    })), {})<br/>    subscriptions = optional(map(object({<br/>      max_delivery_count                        = optional(number, 10)<br/>      lock_duration                             = optional(string)<br/>      default_message_ttl                       = optional(string)<br/>      auto_delete_on_idle                       = optional(string)<br/>      dead_lettering_on_message_expiration      = optional(bool, true)<br/>      dead_lettering_on_filter_evaluation_error = optional(bool, true)<br/>      batched_operations_enabled                = optional(bool)<br/>      requires_session                          = optional(bool)<br/>      forward_to                                = optional(string)<br/>      forward_dead_lettered_messages_to         = optional(string)<br/>      status                                    = optional(string)<br/>      rules = optional(map(object({<br/>        filter_type = string<br/>        sql_filter  = optional(string)<br/>        action      = optional(string)<br/>        correlation_filter = optional(object({<br/>          content_type        = optional(string)<br/>          correlation_id      = optional(string)<br/>          label               = optional(string)<br/>          message_id          = optional(string)<br/>          reply_to            = optional(string)<br/>          reply_to_session_id = optional(string)<br/>          session_id          = optional(string)<br/>          to                  = optional(string)<br/>          properties          = optional(map(string))<br/>        }))<br/>      })), {})<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_workload"></a> [workload](#input\_workload) | Workload or application name used in the generated namespace name, for example `orders`. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_authorization_rule_connection_strings"></a> [authorization\_rule\_connection\_strings](#output\_authorization\_rule\_connection\_strings) | Primary and secondary connection strings of the SAS authorization rules, keyed by "namespace/<rule>", "queue/<queue>/<rule>" or "topic/<topic>/<rule>". Empty unless local\_auth\_enabled is true and rules are defined. |
| <a name="output_identity_principal_id"></a> [identity\_principal\_id](#output\_identity\_principal\_id) | Principal ID of the namespace's system-assigned identity, or null when none is configured. |
| <a name="output_namespace_endpoint"></a> [namespace\_endpoint](#output\_namespace\_endpoint) | URL clients use to reach the namespace. |
| <a name="output_namespace_id"></a> [namespace\_id](#output\_namespace\_id) | Resource ID of the Service Bus namespace. |
| <a name="output_namespace_name"></a> [namespace\_name](#output\_namespace\_name) | Name of the Service Bus namespace. |
| <a name="output_queue_ids"></a> [queue\_ids](#output\_queue\_ids) | Resource IDs of the queues, keyed by queue name. |
| <a name="output_subscription_ids"></a> [subscription\_ids](#output\_subscription\_ids) | Resource IDs of the subscriptions, keyed by "<topic>/<subscription>". |
| <a name="output_topic_ids"></a> [topic\_ids](#output\_topic\_ids) | Resource IDs of the topics, keyed by topic name. |
<!-- END_TF_DOCS -->

## Roadmap

- Private endpoint support and private DNS integration
- Customer-managed key encryption
- Geo-disaster-recovery pairing
- An opt-in test that deploys to a real subscription and tears it down
- Publish to the Terraform Registry

## Contributing

Run `terraform fmt -recursive` and `terraform test` before opening a pull request. If you change an input or output, regenerate the docs with `terraform-docs .`.

## License

[MIT](LICENSE)
