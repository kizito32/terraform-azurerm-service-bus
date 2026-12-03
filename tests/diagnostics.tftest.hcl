mock_provider "azurerm" {}

variables {
  resource_group_name = "rg-test"
  location            = "westeurope"
  workload            = "orders"
  environment         = "dev"
}

run "has_no_diagnostic_setting_by_default" {
  command = plan

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 0
    error_message = "No diagnostic setting should be created without a workspace."
  }
}

run "sends_logs_and_metrics_to_log_analytics" {
  command = plan

  variables {
    log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this) == 1
    error_message = "A diagnostic setting should be created when a workspace is given."
  }

  assert {
    condition     = azurerm_monitor_diagnostic_setting.this[0].name == "send-to-log-analytics"
    error_message = "The default diagnostic setting name should be used."
  }
}

run "uses_the_requested_log_category_groups" {
  command = plan

  variables {
    log_analytics_workspace_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg/providers/Microsoft.OperationalInsights/workspaces/law"
    diagnostic_log_category_groups = ["audit"]
  }

  assert {
    condition     = length(azurerm_monitor_diagnostic_setting.this[0].enabled_log) == 1
    error_message = "Exactly the requested log category group should be enabled."
  }
}
