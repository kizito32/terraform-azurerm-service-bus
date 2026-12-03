config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "azurerm" {
  enabled = true
  version = "0.33.0"
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# prevent_destroy cannot be set from a variable, so adding it would stop every consumer from
# destroying the namespace (for example in dev and test). Consumers who want it can add it to
# their own configuration or use a resource lock.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}
