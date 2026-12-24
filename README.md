<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure Windows Web App

Azure Windows web apps on App Service plans (dedicated B/S/P, App Service Environments) with secure
defaults, managed identities, and the full provider surface.

[![CI](https://github.com/libre-devops/terraform-azurerm-windows-web-app/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-windows-web-app/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-windows-web-app?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-windows-web-app/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-windows-web-app)](./LICENSE)

---

## Overview

```hcl
module "windows_web_app" {
  source  = "libre-devops/windows-web-app/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-dev-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  web_apps = {
    "app-web-ldo-uks-dev-001" = {
      site_config = { application_stack = { current_stack = "dotnet" } }
    }
  }
}
```

That single entry gets a dedicated B1 plan, a system-assigned identity plus a user-assigned
identity the module creates (`"SystemAssigned, UserAssigned"`), and secure defaults the provider
does not give you: `https_only` on, FTP and WebDeploy basic auth off, `ftps_state` defaulted to
`Disabled`, and a `minimum_tls_version` floor of 1.2. Every default has an explicit override.

- **Plans as a map.** Multiple apps share a plan via `service_plan_key`, `service_plan_id`
  brings your own, `app_service_environment_id` places a plan on an ASE, and an app that
  references no plan gets its own B1 automatically.
- **Identity.** `identity` is the app's own identity: unset means SystemAssigned,
  `{ type = "None" }` means none, and `UserAssigned` or `"SystemAssigned, UserAssigned"` take
  `identity_ids`. The module also creates a user-assigned identity per app
  (`create_user_assigned_identity`, default `true`) and adds it to the app's identities; it is the
  identity for App Insights Entra ID ingestion and managed identity container registry pulls. An
  app with no identity at all sets `identity = { type = "None" }` and
  `create_user_assigned_identity = false`.
- **Deployment.** Windows web apps always have a Kudu (SCM) site, so both
  `az webapp deployment source config-zip` and `zip_deploy_file` deploy a zipped app.
  `zip_deploy_file` uses the basic-auth publishing profile this module disables by default, so it
  also needs `webdeploy_publish_basic_authentication_enabled = true` plus
  `WEBSITE_RUN_FROM_PACKAGE` or `SCM_DO_BUILD_DURING_DEPLOYMENT` in `app_settings` (a validation
  enforces the pairing). Without basic auth, push the package with Entra ID after apply, as this
  repo's CI does: apply, push the static site, check the served page carries the example's marker
  (an app with nothing deployed already answers with the platform's default page), destroy.
- **Application Insights, AAD-ingestion ready.** Pass the connection string and the AI id and
  the module wires the app setting, the AAD ingestion auth string, and the Monitoring Metrics
  Publisher grant (gated on a plan-known flag).
- **The full provider surface, Windows flavour.** `application_stack` with `current_stack` and
  the Windows runtimes (.NET and .NET Core, Node, PHP, Java with Tomcat/JBoss, Python, and
  Windows containers), the Windows-only `virtual_application` and `handler_mapping` IIS blocks,
  `auth_settings` and `auth_settings_v2` in full, the `logs` block (file system and blob),
  `auto_heal_setting` with all trigger shapes including the Windows `private_memory_kb` ceiling,
  backup, connection strings, sticky settings, storage mounts, IP restrictions with headers, and
  VNet integration.

## Upgrading from 5.0.x to 5.1.0

**System-assigned identity by default.** `identity` now follows the libre-devops standard: unset
means SystemAssigned. An app with `create_user_assigned_identity = false` and no `identity` had no
identity; it now gains a system-assigned identity in place on the next apply. To keep it without
one, add this line to the app:

```hcl
identity = { type = "None" }
```

An app on the defaults (the module-created user-assigned identity, attached as
`"SystemAssigned, UserAssigned"`) plans as it did on 5.0.x, and so does an app that sets `identity`
with `create_user_assigned_identity = false`.

`identity` no longer needs `create_user_assigned_identity = false`: the module-created identity is
added to what `identity` gives, so `identity = { type = "None" }` or a `UserAssigned` identity with
the default `create_user_assigned_identity = true` leaves the app with user-assigned identities
only. The plan also checks `identity`: `type` must be `None`, `SystemAssigned`, `UserAssigned` or
`"SystemAssigned, UserAssigned"`, and `identity_ids` is required for a `UserAssigned` type and not
allowed for the others.

## Upgrading from 4.x

Version 5 of this module requires azurerm `>= 5.0.0, < 6.0.0`. No input is renamed or removed.

azurerm 5 dropped `VS2017` and `VS2019` from `remote_debugging_version`, leaving `VS2022`. The
module now rejects the two old values with a message naming `VS2022`, ahead of the provider's own
error.

azurerm 5 also changed `virtual_network_image_pull_enabled`: in 4.x, leaving it unset kept whatever
value the app had in Azure; in 5.x, unset means `false`. The module cannot restore the old
behaviour, because there is no value that means "keep what Azure has", so its input still defaults
to unset. Most apps are already `false` and see no change. An app with image pull over the virtual
network turned on will show a plan to turn it off: set `virtual_network_image_pull_enabled = true`
on that app to keep it.

azurerm 5 registers no resource providers by default. The module's resources need `Microsoft.Web`
and `Microsoft.ManagedIdentity`, plus `Microsoft.Authorization` when it grants the Application
Insights role; list them in the provider's `resource_providers_to_register`, as the examples do.

## Examples

- [`examples/minimal`](./examples/minimal) - the one-entry call above, a static site IIS serves,
  applied and verified in CI.
- [`examples/complete`](./examples/complete) - a shared B1 plan hosting a static .NET-stack site
  (App Insights with AAD ingestion, always_on, a health check, CORS, TLS 1.3) next to a second
  app exercising the Windows-only surface (a virtual application, an IIS handler mapping,
  file-system logs, and an auto-heal rule on a private-memory ceiling).

Slots are a deliberate non-goal for now (`azurerm_windows_web_app_slot` is its own resource and
can compose with this module's outputs).

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `https_only` | `azurerm_windows_web_app` | Set `https_only` to true, so that plain HTTP requests are redirected to HTTPS. |
| `minimum_tls_1_2` | `azurerm_windows_web_app` | Set `minimum_tls_version` in `site_config` to 1.2 or 1.3, so that nobody can connect with TLS 1.0 or 1.1, which are no longer considered secure. |
| `ftp_off` | `azurerm_windows_web_app` | Set `ftps_state` in `site_config` to Disabled, so that nobody can change the app's files over FTP or FTPS. Ignore this if you still deploy over FTPS, and then use FtpsOnly and never AllAllowed. |
| `ftp_basic_auth_off` | `azurerm_windows_web_app` | Set `ftp_publish_basic_authentication_enabled` to false, so that nobody can sign in over FTP with the publishing user name and password. |
| `webdeploy_basic_auth_off` | `azurerm_windows_web_app` | Set `webdeploy_publish_basic_authentication_enabled` to false, so that a deployment signs in with Microsoft Entra ID and not with the publishing password. Ignore this if the app uses `zip_deploy_file`, which needs that password. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| AVD-AZU-0003 | app | App Service authentication not enabled | App authentication (Easy Auth) is app-specific and cannot be a module default: plenty of web apps are intentionally public or authenticate in application code. The module exposes the full auth_settings and auth_settings_v2 trees so callers that want platform auth can enable it; leaving it off by default is a deliberate choice, not an oversight. |
| AVD-AZU-0001 | app | Client certificates (mutual TLS) not required | Client certificate (mutual TLS) enforcement is app-specific: it breaks ordinary browser and API clients, so it cannot be a sensible default. The module exposes client_certificate_enabled/mode for apps that need it. |
| AVD-AZU-0005 | app | HTTP/2 not enabled | HTTP/2 is a per-app performance choice, not a security control, and defaulting it on can surprise clients. The module exposes site_config.http2_enabled for callers that want it. |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | 5.16.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_role_assignment.app_insights](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/role_assignment) | resource |
| [azurerm_service_plan.auto](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/service_plan) | resource |
| [azurerm_service_plan.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/service_plan) | resource |
| [azurerm_user_assigned_identity.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/user_assigned_identity) | resource |
| [azurerm_windows_web_app.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/windows_web_app) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_location"></a> [location](#input\_location) | Azure region for all resources in this module. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Id of the resource group the apps live in; the module parses the name from it. | `string` | n/a | yes |
| <a name="input_service_plans"></a> [service\_plans](#input\_service\_plans) | App service plans keyed by name, shareable by multiple apps via service\_plan\_key. sku\_name<br/>defaults to B1; anything the platform supports is accepted (S/P dedicated, and so on).<br/>app\_service\_environment\_id places the plan on an App Service Environment. Apps that<br/>reference no plan get their own dedicated B1 plan automatically. | <pre>map(object({<br/>    os_type                      = optional(string, "Windows")<br/>    sku_name                     = optional(string, "B1")<br/>    app_service_environment_id   = optional(string)<br/>    maximum_elastic_worker_count = optional(number)<br/>    per_site_scaling_enabled     = optional(bool)<br/>    worker_count                 = optional(number)<br/>    zone_balancing_enabled       = optional(bool)<br/>    tags                         = optional(map(string))<br/>  }))</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags applied to all resources; per-app and per-plan tags override these. | `map(string)` | `{}` | no |
| <a name="input_web_apps"></a> [web\_apps](#input\_web\_apps) | Windows web apps keyed by name. Fast to get going: an entry with just an application\_stack<br/>runtime gets a dedicated B1 plan and both identity kinds, with secure defaults the<br/>provider does not give you (https\_only on, FTP and WebDeploy basic auth off, ftps\_state<br/>Disabled, minimum\_tls\_version floored at 1.2). Flexible when it matters: every default has an<br/>explicit override, and the full provider surface is here<br/>(application\_stack including docker, auth\_settings and auth\_settings\_v2, logs, auto\_heal,<br/>backup, mounts, sticky settings, IP restrictions, VNet integration).<br/><br/>PLAN: exactly one of service\_plan\_key (a plan from service\_plans), service\_plan\_id (bring<br/>your own), or neither (dedicated B1 plan created).<br/><br/>IDENTITY: identity is the app's own identity: unset means SystemAssigned, { type = "None" }<br/>means none, and UserAssigned or "SystemAssigned, UserAssigned" take identity\_ids. The module<br/>also creates a user-assigned identity per app by default (create\_user\_assigned\_identity) and<br/>adds it to the app's identities, so an app on the defaults has "SystemAssigned, UserAssigned".<br/>An identity-less app sets identity = { type = "None" } and create\_user\_assigned\_identity = false.<br/><br/>DEPLOY: zip\_deploy\_file relies on the basic-auth publishing profile this module disables by<br/>default, so using it requires webdeploy\_publish\_basic\_authentication\_enabled = true plus<br/>WEBSITE\_RUN\_FROM\_PACKAGE or SCM\_DO\_BUILD\_DURING\_DEPLOYMENT in app\_settings (a validation<br/>enforces the pairing); the AAD path (az webapp deployment source config-zip after apply)<br/>works with basic auth off and is what this repo's CI demonstrates.<br/><br/>APP INSIGHTS: pass app\_insights\_connection\_string to wire the app setting; with an<br/>app\_insights\_id and a module-created identity the AAD ingestion auth string and Monitoring<br/>Metrics Publisher grant are wired too. | <pre>map(object({<br/>    service_plan_key = optional(string)<br/>    service_plan_id  = optional(string)<br/><br/>    # Identity.<br/>    create_user_assigned_identity = optional(bool, true)<br/>    # The app's own identity. Unset means SystemAssigned; type "None" means none. The module-created<br/>    # user-assigned identity (create_user_assigned_identity) is added on top.<br/>    identity = optional(object({<br/>      type         = string<br/>      identity_ids = optional(list(string))<br/>    }))<br/>    key_vault_reference_identity_id = optional(string)<br/><br/>    # Observability. The grant flag exists because the AI id is usually a same-plan module<br/>    # output (unknown until apply), and for_each keys must stay plan-known: set it alongside<br/>    # app_insights_id to grant Monitoring Metrics Publisher to the module-created identity.<br/>    app_insights_connection_string       = optional(string)<br/>    app_insights_id                      = optional(string)<br/>    grant_app_insights_metrics_publisher = optional(bool, false)<br/><br/>    # Security and networking.<br/>    https_only                                     = optional(bool, true)<br/>    public_network_access_enabled                  = optional(bool, true)<br/>    virtual_network_subnet_id                      = optional(string)<br/>    virtual_network_backup_restore_enabled         = optional(bool)<br/>    virtual_network_image_pull_enabled             = optional(bool)<br/>    client_affinity_enabled                        = optional(bool)<br/>    client_certificate_enabled                     = optional(bool)<br/>    client_certificate_mode                        = optional(string)<br/>    client_certificate_exclusion_paths             = optional(string)<br/>    ftp_publish_basic_authentication_enabled       = optional(bool, false)<br/>    webdeploy_publish_basic_authentication_enabled = optional(bool, false)<br/>    enabled                                        = optional(bool, true)<br/><br/>    # Deployment (see description).<br/>    zip_deploy_file = optional(string)<br/><br/>    # Settings.<br/>    app_settings = optional(map(string), {})<br/>    connection_strings = optional(list(object({<br/>      name  = string<br/>      type  = string<br/>      value = string<br/>    })), [])<br/>    sticky_settings = optional(object({<br/>      app_setting_names       = optional(list(string))<br/>      connection_string_names = optional(list(string))<br/>    }))<br/><br/>    # Azure Files / Blob mounts.<br/>    storage_account_mounts = optional(list(object({<br/>      name         = string<br/>      account_name = string<br/>      access_key   = string<br/>      share_name   = string<br/>      type         = string<br/>      mount_path   = optional(string)<br/>    })), [])<br/><br/>    backup = optional(object({<br/>      name                = string<br/>      storage_account_url = string<br/>      enabled             = optional(bool, true)<br/>      schedule = object({<br/>        frequency_interval       = number<br/>        frequency_unit           = string<br/>        keep_at_least_one_backup = optional(bool)<br/>        retention_period_days    = optional(number)<br/>        start_time               = optional(string)<br/>      })<br/>    }))<br/><br/>    logs = optional(object({<br/>      detailed_error_messages = optional(bool)<br/>      failed_request_tracing  = optional(bool)<br/>      application_logs = optional(object({<br/>        file_system_level = string<br/>        azure_blob_storage = optional(object({<br/>          level             = string<br/>          retention_in_days = number<br/>          sas_url           = string<br/>        }))<br/>      }))<br/>      http_logs = optional(object({<br/>        azure_blob_storage = optional(object({<br/>          retention_in_days = optional(number)<br/>          sas_url           = string<br/>        }))<br/>        file_system = optional(object({<br/>          retention_in_days = number<br/>          retention_in_mb   = number<br/>        }))<br/>      }))<br/>    }))<br/><br/>    site_config = optional(object({<br/>      always_on                                     = optional(bool)<br/>      api_definition_url                            = optional(string)<br/>      api_management_api_id                         = optional(string)<br/>      app_command_line                              = optional(string)<br/>      container_registry_managed_identity_client_id = optional(string)<br/>      container_registry_use_managed_identity       = optional(bool)<br/>      default_documents                             = optional(list(string))<br/>      ftps_state                                    = optional(string)<br/>      health_check_eviction_time_in_min             = optional(number)<br/>      health_check_path                             = optional(string)<br/>      http2_enabled                                 = optional(bool)<br/>      ip_restriction_default_action                 = optional(string)<br/>      load_balancing_mode                           = optional(string)<br/>      local_mysql_enabled                           = optional(bool)<br/>      managed_pipeline_mode                         = optional(string)<br/>      minimum_tls_cipher_suite                      = optional(string)<br/>      minimum_tls_version                           = optional(string)<br/>      remote_debugging_enabled                      = optional(bool)<br/>      remote_debugging_version                      = optional(string)<br/>      scm_ip_restriction_default_action             = optional(string)<br/>      scm_minimum_tls_version                       = optional(string)<br/>      scm_use_main_ip_restriction                   = optional(bool)<br/>      use_32_bit_worker                             = optional(bool)<br/>      vnet_route_all_enabled                        = optional(bool)<br/>      websockets_enabled                            = optional(bool)<br/>      worker_count                                  = optional(number)<br/><br/>      application_stack = optional(object({<br/>        current_stack                = optional(string)<br/>        docker_image_name            = optional(string)<br/>        docker_registry_url          = optional(string)<br/>        docker_registry_username     = optional(string)<br/>        docker_registry_password     = optional(string)<br/>        dotnet_version               = optional(string)<br/>        dotnet_core_version          = optional(string)<br/>        java_version                 = optional(string)<br/>        java_container               = optional(string)<br/>        java_container_version       = optional(string)<br/>        java_embedded_server_enabled = optional(bool)<br/>        tomcat_version               = optional(string)<br/>        node_version                 = optional(string)<br/>        php_version                  = optional(string)<br/>        python                       = optional(bool)<br/>      }))<br/><br/>      handler_mappings = optional(list(object({<br/>        extension             = string<br/>        script_processor_path = string<br/>        arguments             = optional(string)<br/>      })), [])<br/><br/>      virtual_applications = optional(list(object({<br/>        physical_path = string<br/>        preload       = bool<br/>        virtual_path  = string<br/>        virtual_directories = optional(list(object({<br/>          physical_path = optional(string)<br/>          virtual_path  = optional(string)<br/>        })), [])<br/>      })), [])<br/><br/>      auto_heal_setting = optional(object({<br/>        action = optional(object({<br/>          action_type                    = string<br/>          minimum_process_execution_time = optional(string)<br/>        }))<br/>        trigger = optional(object({<br/>          private_memory_kb = optional(number)<br/>          requests = optional(object({<br/>            count    = number<br/>            interval = string<br/>          }))<br/>          slow_request = optional(object({<br/>            count      = number<br/>            interval   = string<br/>            time_taken = string<br/>          }))<br/>          slow_request_with_path = optional(list(object({<br/>            count      = number<br/>            interval   = string<br/>            time_taken = string<br/>            path       = optional(string)<br/>          })), [])<br/>          status_code = optional(list(object({<br/>            count             = number<br/>            interval          = string<br/>            status_code_range = string<br/>            path              = optional(string)<br/>            sub_status        = optional(number)<br/>            win32_status_code = optional(number)<br/>          })), [])<br/>        }))<br/>      }))<br/><br/>      cors = optional(object({<br/>        allowed_origins     = optional(list(string))<br/>        support_credentials = optional(bool)<br/>      }))<br/><br/>      ip_restrictions = optional(list(object({<br/>        action                    = optional(string)<br/>        description               = optional(string)<br/>        ip_address                = optional(string)<br/>        name                      = optional(string)<br/>        priority                  = optional(number)<br/>        service_tag               = optional(string)<br/>        virtual_network_subnet_id = optional(string)<br/>        headers = optional(list(object({<br/>          x_azure_fdid      = optional(list(string))<br/>          x_fd_health_probe = optional(list(string))<br/>          x_forwarded_for   = optional(list(string))<br/>          x_forwarded_host  = optional(list(string))<br/>        })))<br/>      })), [])<br/><br/>      scm_ip_restrictions = optional(list(object({<br/>        action                    = optional(string)<br/>        description               = optional(string)<br/>        ip_address                = optional(string)<br/>        name                      = optional(string)<br/>        priority                  = optional(number)<br/>        service_tag               = optional(string)<br/>        virtual_network_subnet_id = optional(string)<br/>        headers = optional(list(object({<br/>          x_azure_fdid      = optional(list(string))<br/>          x_fd_health_probe = optional(list(string))<br/>          x_forwarded_for   = optional(list(string))<br/>          x_forwarded_host  = optional(list(string))<br/>        })))<br/>      })), [])<br/>    }), {})<br/><br/>    auth_settings = optional(object({<br/>      enabled                        = bool<br/>      additional_login_parameters    = optional(map(string))<br/>      allowed_external_redirect_urls = optional(list(string))<br/>      default_provider               = optional(string)<br/>      issuer                         = optional(string)<br/>      runtime_version                = optional(string)<br/>      token_refresh_extension_hours  = optional(number)<br/>      token_store_enabled            = optional(bool)<br/>      unauthenticated_client_action  = optional(string)<br/><br/>      active_directory = optional(object({<br/>        client_id                  = string<br/>        allowed_audiences          = optional(list(string))<br/>        client_secret              = optional(string)<br/>        client_secret_setting_name = optional(string)<br/>      }))<br/>      facebook = optional(object({<br/>        app_id                  = string<br/>        app_secret              = optional(string)<br/>        app_secret_setting_name = optional(string)<br/>        oauth_scopes            = optional(list(string))<br/>      }))<br/>      github = optional(object({<br/>        client_id                  = string<br/>        client_secret              = optional(string)<br/>        client_secret_setting_name = optional(string)<br/>        oauth_scopes               = optional(list(string))<br/>      }))<br/>      google = optional(object({<br/>        client_id                  = string<br/>        client_secret              = optional(string)<br/>        client_secret_setting_name = optional(string)<br/>        oauth_scopes               = optional(list(string))<br/>      }))<br/>      microsoft = optional(object({<br/>        client_id                  = string<br/>        client_secret              = optional(string)<br/>        client_secret_setting_name = optional(string)<br/>        oauth_scopes               = optional(list(string))<br/>      }))<br/>      twitter = optional(object({<br/>        consumer_key                 = string<br/>        consumer_secret              = optional(string)<br/>        consumer_secret_setting_name = optional(string)<br/>      }))<br/>    }))<br/><br/>    auth_settings_v2 = optional(object({<br/>      auth_enabled                            = optional(bool)<br/>      config_file_path                        = optional(string)<br/>      default_provider                        = optional(string)<br/>      excluded_paths                          = optional(list(string))<br/>      forward_proxy_convention                = optional(string)<br/>      forward_proxy_custom_host_header_name   = optional(string)<br/>      forward_proxy_custom_scheme_header_name = optional(string)<br/>      http_route_api_prefix                   = optional(string)<br/>      require_authentication                  = optional(bool)<br/>      require_https                           = optional(bool)<br/>      runtime_version                         = optional(string)<br/>      unauthenticated_action                  = optional(string)<br/><br/>      active_directory_v2 = optional(object({<br/>        client_id                            = string<br/>        tenant_auth_endpoint                 = string<br/>        allowed_applications                 = optional(list(string))<br/>        allowed_audiences                    = optional(list(string))<br/>        allowed_groups                       = optional(list(string))<br/>        allowed_identities                   = optional(list(string))<br/>        client_secret_certificate_thumbprint = optional(string)<br/>        client_secret_setting_name           = optional(string)<br/>        jwt_allowed_client_applications      = optional(list(string))<br/>        jwt_allowed_groups                   = optional(list(string))<br/>        login_parameters                     = optional(map(string))<br/>        www_authentication_disabled          = optional(bool)<br/>      }))<br/>      apple_v2 = optional(object({<br/>        client_id                  = string<br/>        client_secret_setting_name = string<br/>      }))<br/>      azure_static_web_app_v2 = optional(object({<br/>        client_id = string<br/>      }))<br/>      custom_oidc_v2 = optional(list(object({<br/>        client_id                     = string<br/>        name                          = string<br/>        openid_configuration_endpoint = string<br/>        name_claim_type               = optional(string)<br/>        scopes                        = optional(list(string))<br/>      })), [])<br/>      facebook_v2 = optional(object({<br/>        app_id                  = string<br/>        app_secret_setting_name = string<br/>        graph_api_version       = optional(string)<br/>        login_scopes            = optional(list(string))<br/>      }))<br/>      github_v2 = optional(object({<br/>        client_id                  = string<br/>        client_secret_setting_name = string<br/>        login_scopes               = optional(list(string))<br/>      }))<br/>      google_v2 = optional(object({<br/>        client_id                  = string<br/>        client_secret_setting_name = string<br/>        allowed_audiences          = optional(list(string))<br/>        login_scopes               = optional(list(string))<br/>      }))<br/>      microsoft_v2 = optional(object({<br/>        client_id                  = string<br/>        client_secret_setting_name = string<br/>        allowed_audiences          = optional(list(string))<br/>        login_scopes               = optional(list(string))<br/>      }))<br/>      twitter_v2 = optional(object({<br/>        consumer_key                 = string<br/>        consumer_secret_setting_name = string<br/>      }))<br/>      login = optional(object({<br/>        allowed_external_redirect_urls    = optional(list(string))<br/>        cookie_expiration_convention      = optional(string)<br/>        cookie_expiration_time            = optional(string)<br/>        logout_endpoint                   = optional(string)<br/>        nonce_expiration_time             = optional(string)<br/>        preserve_url_fragments_for_logins = optional(bool)<br/>        token_refresh_extension_time      = optional(number)<br/>        token_store_enabled               = optional(bool)<br/>        token_store_path                  = optional(string)<br/>        token_store_sas_setting_name      = optional(string)<br/>        validate_nonce                    = optional(bool)<br/>      }), {})<br/>    }))<br/><br/>    tags = optional(map(string))<br/>  }))</pre> | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_default_hostnames"></a> [default\_hostnames](#output\_default\_hostnames) | Map of app name to default hostname. |
| <a name="output_identity_principal_ids"></a> [identity\_principal\_ids](#output\_identity\_principal\_ids) | Map of app name to { system\_assigned, user\_assigned } principal ids (nulls where an identity kind is absent). |
| <a name="output_possible_outbound_ip_address_lists"></a> [possible\_outbound\_ip\_address\_lists](#output\_possible\_outbound\_ip\_address\_lists) | Map of app name to the possible outbound IP address list. |
| <a name="output_service_plan_ids"></a> [service\_plan\_ids](#output\_service\_plan\_ids) | Map of plan name (or app name for auto-created plans) to plan id. |
| <a name="output_user_assigned_identity_ids"></a> [user\_assigned\_identity\_ids](#output\_user\_assigned\_identity\_ids) | Map of app name to the module-created user assigned identity id (only apps with create\_user\_assigned\_identity). |
| <a name="output_web_app_ids"></a> [web\_app\_ids](#output\_web\_app\_ids) | Map of app name to app id. |
| <a name="output_web_app_ids_zipmap"></a> [web\_app\_ids\_zipmap](#output\_web\_app\_ids\_zipmap) | Map of app name to { name, id } for easy composition. |
| <a name="output_web_apps"></a> [web\_apps](#output\_web\_apps) | Map of app name to the full linux web app object. Sensitive as a whole because the object carries the site credentials and custom\_domain\_verification\_id; the ids, hostnames, and identity maps alongside stay plain for composition. |
<!-- END_TF_DOCS -->
