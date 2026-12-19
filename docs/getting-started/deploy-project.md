[Documentation](../../README.md#documentation) / [Getting started](../../README.md#getting-started)

# Structure of deploy-project.sh

`deploy/deploy-project.sh` is the file of the project that runs the package: it declares what to deploy and sources the parts of the package in a fixed order.
The package does not ship the file, you copy it from project-base when you install the package, see [Installation](installation.md).

## Layout of the file

The file has the paths, a `deploy()` function that declares the configuration and sources the parts, a `merge()` function and a `case` that runs one of them.
The deploy job runs `./deploy/deploy-project.sh deploy`, the merge runs `./deploy/deploy-project.sh merge`.
The skeleton shows the structure, the current file is the [`deploy-project.sh` of project-base](https://github.com/shopsys/shopsys/blob/96b0fe73d77a4ae1472592de15544043ae392d7b/project-base/app/deploy/deploy-project.sh):

```bash
#!/bin/bash -e

BASE_PATH="$(realpath "$(dirname "$0")/..")"
CONFIGURATION_TARGET_PATH="${BASE_PATH}/var/deployment/kubernetes"
BASIC_AUTH_PATH="${BASE_PATH}/deploy/basicHttpAuth"
DEPLOY_TARGET_PATH="${BASE_PATH}/var/deployment/deploy"

function deploy() {
    DOMAINS=(
        DOMAIN_HOSTNAME_1
        DOMAIN_HOSTNAME_2
    )

    ENABLE_AUTOSCALING=true

    declare -A ENVIRONMENT_VARIABLES=(
        ...
    )

    declare -A STOREFRONT_ENVIRONMENT_VARIABLES=(
        ...
    )

    declare -A CRON_INSTANCES=(
        ["cron"]='*/5 * * * *'
    )

    VARS=(
        TAG
        STOREFRONT_TAG
        PROJECT_NAME
        BASE_PATH
        ...
    )

    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    ...
    source "${DEPLOY_TARGET_PATH}/parts/deploy.sh"
}

function merge() {
    DEFAULT_CONSUMERS=(
        "example:example_transport:1"
    )

    source "${BASE_PATH}/vendor/shopsys/deployment/deploy/functions.sh"
    merge_configuration
    create_consumer_manifests "${DEFAULT_CONSUMERS[@]}"
}

case "$1" in
    "deploy")
        deploy
        ;;
    "merge")
        merge
        ;;
    *)
        echo "invalid option"
        exit 1
        ;;
esac
```

## Declarations

`deploy()` declares the configuration the parts read before it sources them.
The variables of the project that the file maps to environment variables are listed in [Variables read by deploy-project.sh of the project](../reference/variables.md#variables-read-by-deploy-projectsh-of-the-project).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `BASE_PATH` | Required | `deploy-project.sh` | The application root, the directory with `deploy/` and `orchestration/`. |
| `CONFIGURATION_TARGET_PATH` | Required | `deploy-project.sh` | The directory the merge copies the manifests of the package and of `orchestration/kubernetes/` to, the parts prepare them there. |
| `BASIC_AUTH_PATH` | Required | `deploy-project.sh` | The htpasswd file the deployment creates the secret `http-auth` from. |
| `DEPLOY_TARGET_PATH` | Required | `deploy-project.sh` | The directory the merge copies `deploy/` of the package to, the parts are sourced from there. |
| `DOMAINS` | Required | `deploy-project.sh` | The names of the variables with the hostnames of the domains, one ingress per domain. |
| `ENABLE_AUTOSCALING` | `false` | Either | `true` deploys the autoscalers of PHP-FPM and the Storefront. |
| `ENVIRONMENT_VARIABLES` | Not set | `deploy-project.sh` | The variables of the consumers, PHP-FPM, cron (with its jobs) and the migration jobs, as an associative array of names in the container and values. |
| `STOREFRONT_ENVIRONMENT_VARIABLES` | Not set | `deploy-project.sh` | The variables of the Storefront container, as an associative array of names in the container and values. |
| `CRON_INSTANCES` | Not set | `deploy-project.sh` | The cron instances as an associative array: the key is the Phing target, the value its crontab schedule. |
| `VARS` | Not set | `deploy-project.sh` | The variables whose `{{<NAME>}}` placeholders are replaced by their values in every manifest, each of them has to be set. |
| `ADMIN_URL` | `admin` | Either | The path of the administration, written to the `{{ADMIN_URL}}` placeholders of the manifests. |

All variables are listed in [Variables](../reference/variables.md).

## Parts and their order

Every part is sourced from `${DEPLOY_TARGET_PATH}/parts/` inside `deploy()` after the declarations, in the order of this table.
A part stops the deployment when it is sourced in a wrong place, the checks are listed in [Deployment checks](../reference/deployment-checks.md).

| Part | Required | Must be sourced | What it prepares |
| --- | --- | --- | --- |
| `functions.sh` | Yes | First, it is not in `parts/` | The functions and colors every part uses. |
| `parts/domains.sh` | Yes | Before `kubernetes-variables.sh` | `domains_urls.yaml` and one ingress per domain, the HTTP auth and the whitelists of the ingresses, the MCP ingress and the Cloudflare guard. |
| `parts/domain-rabbitmq-management.sh` | No, without it the RabbitMQ management is not published | Before `kubernetes-variables.sh` | The hostname and the whitelist of the RabbitMQ management `Ingress`. |
| `parts/consumers.sh` | No, only for a project with `deploy/consumers.yaml` | Before `environment-variables.sh` | The consumers and their autoscalers from `deploy/consumers.yaml`. |
| `parts/environment-variables.sh` | Yes | After `consumers.sh`, before `kubernetes-variables.sh` | `ENVIRONMENT_VARIABLES` and `STOREFRONT_ENVIRONMENT_VARIABLES` written to the containers and the cron environment. |
| `parts/kubernetes-variables.sh` | Yes | After the parts above | The placeholders listed in `VARS`, the components switched off, the patches and resources of the project. |
| `parts/cron.sh` | Yes, without it the cron runs no job | Before `deploy.sh` | The crontab lines from `CRON_INSTANCES`. |
| `parts/autoscaling.sh` | No, without it set `ENABLE_AUTOSCALING` yourself | Before `deploy.sh` | The replicas of the autoscalers of PHP-FPM and the Storefront. |
| `parts/probes.sh` | No, only for a project with `TTFB_PROBES` | After `kubernetes-variables.sh`, right before `deploy.sh` | The TTFB probes from `TTFB_PROBES`. |
| `parts/deploy.sh` | Yes | Last | Nothing: it validates the configuration and deploys, see [Overview](overview.md#how-a-deployment-runs). |

The order also follows from where the declarations have to be:

- `VARS` is declared before `kubernetes-variables.sh`, which adds the variables of the package to it.
- `ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` and `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` are declared before `environment-variables.sh`.
- `TTFB_PROBES` is declared before `probes.sh` and is not changed after it.

To add a part, add its `source` line among the parts with the parts before and after it as context.
This adds `consumers.sh`:

```diff
      source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
+     source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
      source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
```

## The merge function

`merge()` prepares the files the deployment reads.
It sources `functions.sh` from `vendor/shopsys/deployment/deploy/` and calls `merge_configuration`, which copies `kubernetes/` of the package and then `orchestration/kubernetes/` of the project over it to `CONFIGURATION_TARGET_PATH`, and `deploy/` of the package to `DEPLOY_TARGET_PATH`.
Then `create_consumer_manifests` creates a deployment of a consumer for every item of `DEFAULT_CONSUMERS`, each as `<name>:<transports separated by spaces>:<replicas>`.
The consumers are described in [Declare consumers](../guides/consumers.md).

## Related pages

- [Add and remove domains](../guides/domains.md): fill in `DOMAINS`
- [Pass environment variables to the containers](../guides/environment-variables.md): fill in the environment variables
- [Configure the components](../guides/components.md): switch off the Storefront, RabbitMQ or Gotenberg
- [Customize the manifests](../guides/customizing-manifests.md): patch what the package deploys
- [Variables](../reference/variables.md): every variable in one place
