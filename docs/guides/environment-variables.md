[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Pass environment variables to the containers

The deployment writes the variables a project declares to the environment of the containers of the application.
A project defines the variables of its own, e.g. the address of a service, and gives them to the containers it adds by patches.

| At a glance | |
| --- | --- |
| **You set** | `ENVIRONMENT_VARIABLES`, `STOREFRONT_ENVIRONMENT_VARIABLES`, `ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS`, `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` |
| **Where** | `deploy-project.sh` |
| **Default** | The variables of the package only |
| **Cluster** | Nothing extra |

## Setup

Define custom variables or give the variables to a container of your own.

### Define custom variables

1. Create a CI/CD variable with the value, e.g. `PAYMENT_GATEWAY_URL`.
2. Add the variable to the array `ENVIRONMENT_VARIABLES` in `deploy-project.sh`. The key is the name of the variable in the container, the value is usually the CI/CD variable:

   ```diff
       declare -A ENVIRONMENT_VARIABLES=(
           ...
   +       ["PAYMENT_GATEWAY_URL"]=${PAYMENT_GATEWAY_URL}
       )
   ```

The variables of `STOREFRONT_ENVIRONMENT_VARIABLES` are given to the Storefront in the same way.

### Give the variables to a container of your own

The deployment gives the variables to the containers of the package only.
A container you add, e.g. an init container added by a [patch](customizing-manifests.md), gets them when you list it.

1. Quote the placeholders in the manifest of the container (`image: "{{TAG}}"`), the deployment edits the manifest by yq and stops otherwise.
2. List the container in `deploy-project.sh`, right after `ENVIRONMENT_VARIABLES` and before `deploy/parts/environment-variables.sh` is sourced:

   ```diff
       declare -A ENVIRONMENT_VARIABLES=(
           ...
       )

   +   ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
   +       "patches/webserver/grunt-init-container.yaml:grunt"
   +       "patches/webserver/geoip-init-container.yaml:download-geoip-database:GEOIP_ACCOUNT_ID,GEOIP_LICENSE_KEY"
   +   )
   +
   +   STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
   +       "patches/webserver/storefront-translations-init-container.yaml:download-translations"
   +   )
   ```

Every item has the format `<manifest>:<container>[:<variables>]`:

| Key | Default | Description |
| --- | --- | --- |
| `manifest` | Required | The path of the manifest relative to `orchestration/kubernetes/`. It can be a patch, an additional resource or any other manifest of the project. |
| `container` | Required | The name of a container or an init container in the pod template (`spec.template.spec`) of the manifest. |
| `variables` | Not set | The names of the variables the container gets, separated by commas. Without it the container gets all of them. |

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `ENVIRONMENT_VARIABLES` | Not set | `deploy-project.sh` | The variables of the consumers, PHP-FPM, cron (with its jobs) and the migration jobs, as an associative array of names in the container and values. |
| `ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` | Not set | `deploy-project.sh` | Containers of the project that get `ENVIRONMENT_VARIABLES` too, each as `<manifest>:<container>[:<variables>]`. |
| `STOREFRONT_ENVIRONMENT_VARIABLES` | Not set | `deploy-project.sh` | The variables of the Storefront container, as an associative array of names in the container and values. |
| `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` | Not set | `deploy-project.sh` | Containers of the project that get `STOREFRONT_ENVIRONMENT_VARIABLES` too, each as `<manifest>:<container>[:<variables>]`. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The part `deploy/parts/environment-variables.sh` writes the variables to the manifests while the parts prepare them, before anything is deployed.

- **Containers**: `ENVIRONMENT_VARIABLES` goes to the consumers, PHP-FPM, cron and the migration jobs, `STOREFRONT_ENVIRONMENT_VARIABLES` to the Storefront unless it is switched off, see [Configure the components](components.md).
- **Cron jobs**: the cron container runs its jobs with the same variables, the part writes them to the environment file of the jobs.
- **Set by the package**: `MAILER_FORCE_WHITELIST` is `false` with `RUNNING_PRODUCTION=1` and `true` otherwise. The package sets it after your declaration, so it overwrites a value of `MAILER_FORCE_WHITELIST` in `ENVIRONMENT_VARIABLES`.
- **Added to the Storefront**: `DOMAIN_HOSTNAME_<number>` and `PUBLIC_GRAPHQL_ENDPOINT_HOSTNAME_<number>` of every domain and `INTERNAL_ENDPOINT` are added to the Storefront container only. The containers of `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` get none of these three groups.
- **Extra containers**: the variables are added to the end of the `env` of the container. A variable the container already defines in its manifest is kept as it is.
- **Switched off Storefront**: the containers of the arrays of extra containers get the variables anyway, a container of a patch that is not applied is not deployed.
- **Empty value**: a variable with an empty value is skipped.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A container listed in an array of extra containers is not in its manifest | Preparation | Stops | `<array> contains "<item>", but the manifest "<manifest>" has no container or init container named "<container>" in spec.template.spec` |
| A manifest listed in an array of extra containers does not exist | Preparation | Stops | `<array> contains "<item>", but the manifest "<manifest>" does not exist (the path is relative to orchestration/kubernetes/)` |
| A manifest listed in an array of extra containers has an unquoted placeholder | Preparation | Stops | `<array> contains "<item>", but the manifest "<manifest>" contains an unquoted placeholder, quote it (e.g. image: "{{TAG}}")` |
| A variable has an empty value | Preparation | Skips the variable | `Variable '<name>' couldn't be set because it's empty` |
| A variable listed for an extra container is not defined | Preparation | Stops | `<array> contains "<item>", but the variable "<name>" is not defined in <map>` |
| An array of extra containers is declared after `deploy/parts/environment-variables.sh` | Preparation | Stops | `<array> was not processed, define it before deploy/parts/environment-variables.sh of the package is loaded` |

The log of a deployment with a variable that has an empty value:

<!-- tests/scenarios/special-env-values/expected/output.log -->
```text
Prepare environment variables Variable 'EMPTY_VALUE' couldn't be set because it's empty
[OK]
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

## Related pages

- [Customize the manifests](customizing-manifests.md): patches that add containers
- [Configure the components](components.md): the Storefront and its variables
- [Structure of deploy-project.sh](../getting-started/deploy-project.md): the order of the parts
- [Variables](../reference/variables.md): every variable in one place
