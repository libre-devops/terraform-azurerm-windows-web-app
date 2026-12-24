policytest {
  targets = ["windows_web_app.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "azurerm_windows_web_app" "module_defaults" {
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.2", ftps_state = "Disabled" }]
  }
}

resource "azurerm_windows_web_app" "tls_1_3" {
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.3", ftps_state = "Disabled" }]
  }
}

resource "azurerm_windows_web_app" "http_allowed" {
  expect_failure = true
  attrs = {
    https_only                                     = false
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.2", ftps_state = "Disabled" }]
  }
}

resource "azurerm_windows_web_app" "tls_1_1" {
  expect_failure = true
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.1", ftps_state = "Disabled" }]
  }
}

resource "azurerm_windows_web_app" "tls_version_null" {
  expect_failure = true
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = null, ftps_state = "Disabled" }]
  }
}

resource "azurerm_windows_web_app" "ftps_only" {
  expect_failure = true
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.2", ftps_state = "FtpsOnly" }]
  }
}

resource "azurerm_windows_web_app" "ftps_state_null" {
  expect_failure = true
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.2", ftps_state = null }]
  }
}

resource "azurerm_windows_web_app" "ftp_password_allowed" {
  expect_failure = true
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = true
    webdeploy_publish_basic_authentication_enabled = false
    site_config                                    = [{ minimum_tls_version = "1.2", ftps_state = "Disabled" }]
  }
}

resource "azurerm_windows_web_app" "webdeploy_password_allowed" {
  expect_failure = true
  attrs = {
    https_only                                     = true
    ftp_publish_basic_authentication_enabled       = false
    webdeploy_publish_basic_authentication_enabled = true
    site_config                                    = [{ minimum_tls_version = "1.2", ftps_state = "Disabled" }]
  }
}
