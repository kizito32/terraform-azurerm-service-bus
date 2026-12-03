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
