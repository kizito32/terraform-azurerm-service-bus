# Changelog

All notable changes to this module are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0]

### Added

- Service Bus namespace with secure defaults (TLS 1.2, shared access keys off)
- Queues, topics, subscriptions and filter rules (SQL and correlation filters)
- Microsoft Entra ID role assignments at namespace, queue or topic scope
- Optional SAS authorization rules for namespace, queues and topics
- Optional managed identity, Premium capacity and partitions, network rule set
- Optional diagnostic setting to Log Analytics
- Naming helper with validation
- Native `terraform test` suite using a mocked provider, three examples, and CI
