# The secure defaults of this module's Windows web apps. In an HCP Terraform or Terraform
# Enterprise policy set they check every azurerm_windows_web_app in a plan, whichever module or
# resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_windows_web_app" "https_only" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.https_only == true
    error_message = "Set https_only to true, so that plain HTTP requests are redirected to HTTPS."
  }
}

resource_policy "azurerm_windows_web_app" "minimum_tls_1_2" {
  enforcement_level = "advisory"

  enforce {
    condition = core::anytrue([
      for site in attrs.site_config : site.minimum_tls_version == "1.2" || site.minimum_tls_version == "1.3"
    ])
    error_message = "Set minimum_tls_version in site_config to 1.2 or 1.3, so that nobody can connect with TLS 1.0 or 1.1, which are no longer considered secure."
  }
}

resource_policy "azurerm_windows_web_app" "ftp_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = core::anytrue([for site in attrs.site_config : site.ftps_state == "Disabled"])
    error_message = "Set ftps_state in site_config to Disabled, so that nobody can change the app's files over FTP or FTPS. Ignore this if you still deploy over FTPS, and then use FtpsOnly and never AllAllowed."
  }
}

resource_policy "azurerm_windows_web_app" "ftp_basic_auth_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.ftp_publish_basic_authentication_enabled == false
    error_message = "Set ftp_publish_basic_authentication_enabled to false, so that nobody can sign in over FTP with the publishing user name and password."
  }
}

resource_policy "azurerm_windows_web_app" "webdeploy_basic_auth_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.webdeploy_publish_basic_authentication_enabled == false
    error_message = "Set webdeploy_publish_basic_authentication_enabled to false, so that a deployment signs in with Microsoft Entra ID and not with the publishing password. Ignore this if the app uses zip_deploy_file, which needs that password."
  }
}
