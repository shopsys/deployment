[Documentation](../../README.md#documentation) / [Reference](../../README.md#reference)

# Variables

This page lists every variable a project sets for the deployment, with its default and where it is set.
The variables are grouped by the page that explains them, in the order of the documentation.

A switch is a variable of the package whose description says what `1` or `0` does.
It also accepts `true` or `yes` for `1` and `false` or `no` for `0`, in any letter case and ignoring surrounding whitespace.
An empty switch counts as not set, and any other value stops the deployment.
Once a part has read them, `ENABLE_AUTOSCALING`, `ENABLE_CONSUMER_AUTOSCALING`, `GCLOUD_DEPLOY` and `DISABLE_WEBSITE_RUNNING_CHECK` hold `true` or `false` and the other switches `1` or `0`, which matters to a script of your own that compares them.

## Installation

See [Installation](../getting-started/installation.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CI_REGISTRY` | Required | Predefined by GitLab | The registry server of the secret `dockerregistry` the pods pull the images with. Not used with `GCLOUD_DEPLOY=1`. |
| `CONFIG_DIRECTORY` | `config` | Either | The directory of `domains_urls.yaml.dist` (or `.yml.dist`), relative to the application root. The generated `domains_urls.yaml` is mounted at the same path in the containers, an older application uses `app/config`. |
| `DEPLOY_REGISTER_PASSWORD` | Required | CI/CD variable | The password of `DEPLOY_REGISTER_USER`. Required also with `GCLOUD_DEPLOY=1`, which does not use it. |
| `DEPLOY_REGISTER_USER` | Required | CI/CD variable | The user the deployment creates the secret `dockerregistry` for `CI_REGISTRY` with, the pods pull the images with the secret. Required also with `GCLOUD_DEPLOY=1`, which does not use it. |
| `DISPLAY_FINAL_CONFIGURATION` | Required | CI/CD variable | `1` prints the built manifests of the migration job and of the webserver to the job log, `0` does not. The manifests include the values of the environment variables of the containers. |
| `FIRST_DEPLOY` | `0` | CI/CD variable | `1` runs the migration job of the first deployment (`phing cluster-first-deploy`), which drops all tables of the database, instead of that of a continuous deployment. It stops the deployment with `RUNNING_PRODUCTION=1`, set it to `0` once the environment is deployed. |
| `FIRST_DEPLOY_LOAD_DEMO_DATA` | `0` | CI/CD variable | `1` loads the demo data in the first deployment, together with `FIRST_DEPLOY=1`. |
| `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` | Not set | CI/CD variable | The JSON key of the service account of the secret `dockerregistry` with `GCLOUD_DEPLOY=1`. |
| `GCLOUD_CONTAINER_REGISTRY_EMAIL` | Not set | CI/CD variable | The email of the secret `dockerregistry` with `GCLOUD_DEPLOY=1`. |
| `GCLOUD_DEPLOY` | `0` | CI/CD variable | `1` creates the secret `dockerregistry` for `eu.gcr.io` from `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` instead of `DEPLOY_REGISTER_USER`. |
| `KUBE_CONFIG` | Required | `.gitlab-ci.yml` | The kubeconfig of the deployment account, written to `/root/.kube/config` by the deploy job of `.gitlab-ci.yml`. |
| `PROJECT_NAME` | Required | CI/CD variable | The namespace of the environment, `<project>-<environment>` (`myproject-prod`): the part before the first dash is the project, the second dash-separated part the environment, which differs between production and devel. The `deploy-project.sh` of project-base also uses it for the database name and user, the S3 access key and bucket and the prefixes of the Elasticsearch indexes and the Redis keys. |
| `RUNNING_PRODUCTION` | Required | CI/CD variable | `1` for a production environment, whose domains have no HTTP auth unless listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`. `0` adds HTTP auth to every domain, sets `MAILER_FORCE_WHITELIST=true`, lowers the resource requests and keeps the autoscalers at 2 replicas. |
| `S3_ENDPOINT` | Required | CI/CD variable | The address of the S3 storage, written to the `{{S3_ENDPOINT}}` placeholders of the manifests. |
| `STOREFRONT_TAG` | Required | `.gitlab-ci.yml` | The image of the Storefront, written to the `{{STOREFRONT_TAG}}` placeholder when it is listed in `VARS`. Not needed with `STOREFRONT_ENABLED=0`, remove it from `VARS` then. |
| `TAG` | Required | `.gitlab-ci.yml` | The image of the application (PHP-FPM, cron, the consumers and the migration job), written to the `{{TAG}}` placeholders when it is listed in `VARS`. |

## Variables read by deploy-project.sh of the project

The package does not read these variables: the [`deploy-project.sh` of project-base](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/deploy/deploy-project.sh) gives them to the containers in `ENVIRONMENT_VARIABLES` and passes further variables of the integrations of the application, which are not listed here.

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `APP_SECRET` | Not set | CI/CD variable | Adds entropy to the security related operations of the application, given to the containers as `APP_SECRET`. |
| `CI_COMMIT_SHORT_SHA` | Not set | Predefined by GitLab | Given to the containers and to the Storefront as `SENTRY_RELEASE`. |
| `CI_ENVIRONMENT_SLUG` | Required | Predefined by GitLab | Listed in `VARS` and given to the containers and to the Storefront as `SENTRY_ENVIRONMENT`. GitLab sets it only for the jobs with `environment:`. |
| `ELASTICSEARCH_URLS` | Not set | CI/CD variable | The address of Elasticsearch, given to the containers as `ELASTICSEARCH_HOST`. |
| `FORCE_ELASTIC_LIMITS` | `false` | CI/CD variable | Given to the containers as `FORCE_ELASTIC_LIMITS`. |
| `GOTENBERG_DSN` | `http://gotenberg:3000` | CI/CD variable | Given to the containers as `GOTENBERG_DSN`. |
| `IGNORE_DEFAULT_ADMIN_PASSWORD_CHECK` | `0` | CI/CD variable | Given to the containers as `IGNORE_DEFAULT_ADMIN_PASSWORD_CHECK`. |
| `MAILER_DSN` | Not set | CI/CD variable | Given to the containers as `MAILER_DSN`. |
| `MCP_DATABASE_PASSWORD` | Not set | CI/CD variable | Given to the containers as `MCP_DATABASE_PASSWORD`. |
| `MCP_DATABASE_USER` | Not set | CI/CD variable | Given to the containers as `MCP_DATABASE_USER`. |
| `MESSENGER_TRANSPORT_DSN` | Not set | CI/CD variable | Given to the containers as `MESSENGER_TRANSPORT_DSN`. |
| `POSTGRES_DATABASE_IP_ADDRESS` | Not set | CI/CD variable | The host address of the PostgreSQL server, given to the containers as `DATABASE_HOST`. |
| `POSTGRES_DATABASE_PASSWORD` | Not set | CI/CD variable | The password of the PostgreSQL user, which is named by `PROJECT_NAME`, given to the containers as `DATABASE_PASSWORD`. |
| `POSTGRES_DATABASE_PORT` | Not set | CI/CD variable | The port of the PostgreSQL server, given to the containers as `DATABASE_PORT`. |
| `S3_REGION` | `us-east-1` | CI/CD variable | Given to the containers as `S3_REGION`. |
| `S3_SECRET` | Not set | CI/CD variable | The secret key of the S3 storage, whose access key is `PROJECT_NAME`, given to the containers as `S3_SECRET`. |
| `SENTRY_DSN` | Not set | CI/CD variable | Given to the containers and to the Storefront as `SENTRY_DSN` when it is set. |
| `SERVER_TIMING` | `0` | CI/CD variable | Given to the Storefront as `SERVER_TIMING`. |

## Structure of deploy-project.sh

See [Structure of deploy-project.sh](../getting-started/deploy-project.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `ADMIN_URL` | `admin` | Either | The path of the administration, written to the `{{ADMIN_URL}}` placeholders of the manifests. |
| `BASE_PATH` | Required | `deploy-project.sh` | The application root, the directory with `deploy/` and `orchestration/`. |
| `BASIC_AUTH_PATH` | Required | `deploy-project.sh` | The htpasswd file the deployment creates the secret `http-auth` from. The secret is created when `RUNNING_PRODUCTION=0` or `FORCE_HTTP_AUTH_IN_PRODUCTION` lists a domain. |
| `CONFIGURATION_TARGET_PATH` | Required | `deploy-project.sh` | The directory the merge copies the manifests of the package and of `orchestration/kubernetes/` to, the parts prepare them there. |
| `DEPLOY_TARGET_PATH` | Required | `deploy-project.sh` | The directory the merge copies `deploy/` of the package to, the parts are sourced from there. |
| `VARS` | Not set | `deploy-project.sh` | The variables whose `{{<NAME>}}` placeholders are replaced by their values in every manifest, each of them has to be set. Declare it before `deploy/parts/kubernetes-variables.sh` is sourced, which adds the variables of the package to it. |

## Add and remove domains

See [Add and remove domains](../guides/domains.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DISABLE_WEBSITE_RUNNING_CHECK` | `0` | Either | `1` skips the check of the websites at the end of the deployment. |
| `DOMAIN_HOSTNAME_<number>` | Required | CI/CD variable | The hostname of a domain, optionally followed by a path (`www.example.com/en`), without `https://`. `DOMAIN_HOSTNAME_1` is always required. |
| `DOMAINS` | Required | `deploy-project.sh` | The names of the variables with the hostnames of the domains, one ingress per domain. Their order is the order of `domains_urls.yaml`, and the first domain also publishes the MCP paths. |
| `FORCE_HTTP_AUTH_IN_PRODUCTION` | Not set | `deploy-project.sh` | The names of the variables of the domains that keep the HTTP auth with `RUNNING_PRODUCTION=1`. With `RUNNING_PRODUCTION=0` every domain has the HTTP auth. |

## Restrict access to the domains

See [Restrict access to the domains](../guides/access.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DEFAULT_WHITELIST_IPS` | Not set | `deploy-project.sh` | Comma-separated addresses or ranges that skip the HTTP auth on every environment, merged with `WHITELIST_IPS`. They do not restrict a domain without HTTP auth. |
| `HTTP_AUTH_CREDENTIALS` | Not set | Either | The `username:password` the check of the websites and the TTFB probes sign in with on the domains with HTTP auth. Without it the check of the websites uses `username:password` and the TTFB probes are skipped. |
| `MCP_INGRESS_ENABLED` | `1` | Either | `1` publishes the MCP paths of the first domain by the ingress `eshop-mcp`, which has no HTTP auth. `0` leaves the ingress out. |
| `MCP_IP_WHITELIST` | Not set | Either | Comma-separated addresses or ranges allowed to reach the ingress `eshop-mcp`. Without it every address can reach it. |
| `WHITELIST_IPS` | Not set | CI/CD variable | Comma-separated addresses or ranges that skip the HTTP auth on this environment, merged with `DEFAULT_WHITELIST_IPS`. They do not restrict a domain without HTTP auth. |

## Pass environment variables to the containers

See [Pass environment variables to the containers](../guides/environment-variables.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `ENVIRONMENT_VARIABLES` | Not set | `deploy-project.sh` | The variables of the consumers, PHP-FPM, cron (with its jobs) and the migration jobs, as an associative array of names in the container and values. The package sets `MAILER_FORCE_WHITELIST` to `false` with `RUNNING_PRODUCTION=1` and to `true` otherwise, over a value of the project. |
| `ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` | Not set | `deploy-project.sh` | Containers of the project that get `ENVIRONMENT_VARIABLES` too, each as `<manifest>:<container>[:<variables>]`. Declare it before `deploy/parts/environment-variables.sh` is sourced. |
| `STOREFRONT_ENVIRONMENT_VARIABLES` | Not set | `deploy-project.sh` | The variables of the Storefront container, as an associative array of names in the container and values. The package adds `DOMAIN_HOSTNAME_<number>` and `PUBLIC_GRAPHQL_ENDPOINT_HOSTNAME_<number>` of every domain and `INTERNAL_ENDPOINT`. |
| `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` | Not set | `deploy-project.sh` | Containers of the project that get `STOREFRONT_ENVIRONMENT_VARIABLES` too, each as `<manifest>:<container>[:<variables>]`. Declare it before `deploy/parts/environment-variables.sh` is sourced. |

## Configure the components

See [Configure the components](../guides/components.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `GOTENBERG_ENABLED` | `1` | Either | `0` switches Gotenberg off, it is not deployed. |
| `GOTENBERG_VERSION` | `gotenberg/gotenberg:8` | Either | The image of Gotenberg, repository and tag. |
| `NGINX_VERSION` | `nginx:1.31-alpine` | Either | The image of nginx in the PHP-FPM pod, repository and tag. |
| `RABBITMQ_DEFAULT_PASS` | Required | CI/CD variable | The password of `RABBITMQ_DEFAULT_USER`, written to the `{{RABBITMQ_DEFAULT_PASS}}` placeholder when it is listed in `VARS`. Not needed with `RABBITMQ_ENABLED=0`, remove it from `VARS` then. |
| `RABBITMQ_DEFAULT_USER` | Required | CI/CD variable | The user of RabbitMQ and its management, written to the `{{RABBITMQ_DEFAULT_USER}}` placeholder when it is listed in `VARS`. Not needed with `RABBITMQ_ENABLED=0`, remove it from `VARS` then. |
| `RABBITMQ_DOMAIN_HOSTNAME` | `rabbitmq.${DOMAIN_HOSTNAME_1}` | Either | The hostname `deploy/parts/domain-rabbitmq-management.sh` publishes the RabbitMQ management on. |
| `RABBITMQ_ENABLED` | `1` | Either | `0` switches RabbitMQ off, it is not deployed and its management is not published. |
| `RABBITMQ_IP_WHITELIST` | Required | CI/CD variable | Comma-separated addresses or ranges allowed to reach the RabbitMQ management. An empty value stops the deployment while it is listed in `VARS`, remove it from `VARS` to let every address reach the management. |
| `RABBITMQ_VERSION` | `rabbitmq:4.1-management-alpine` | Either | The image of RabbitMQ, repository and tag. |
| `REDIS_EXPORTER_VERSION` | `oliver006/redis_exporter` | Either | The image of the Redis exporter in the Redis pod, repository and tag. |
| `REDIS_VERSION` | `redis:7.4-alpine` | Either | The image of Redis, repository and tag. |
| `STOREFRONT_ENABLED` | `1` | Either | `0` switches the Storefront off, it is not deployed, waited for, scaled or cleaned. |
| `USING_STOREFRONT` | Not set | Either | Not used by the package, the deployment warns when it is set. `STOREFRONT_ENABLED=0` switches the Storefront off. |

## Add cron instances

See [Add cron instances](../guides/cron.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CRON_INSTANCES` | Not set | `deploy-project.sh` | The cron instances as an associative array: the key is the Phing target, the value its crontab schedule. |

## Declare consumers

See [Declare consumers](../guides/consumers.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DEFAULT_CONSUMERS` | Not set | `deploy-project.sh` | The consumers declared in the `merge()` function, each as `<name>:<transports separated by spaces>:<replicas>`. Autoscaling cannot be declared there, `deploy/consumers.yaml` declares it. |

## Autoscale consumers by queue backlog

See [Autoscale consumers by queue backlog](../guides/consumer-autoscaling.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `ENABLE_CONSUMER_AUTOSCALING` | `0` | Either | `1` deploys an autoscaler for every consumer with an `autoscaling` block in `deploy/consumers.yaml`, `0` runs every consumer with its static `replicas`. |

## Autoscale PHP-FPM and the Storefront

See [Autoscale PHP-FPM and the Storefront](../guides/autoscaling.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DOWNSCALE_RESOURCE` | `0` | Either | `1` lowers the resource requests as `RUNNING_PRODUCTION=0` does: the CPU of PHP-FPM, nginx, Redis, RabbitMQ and the Storefront to `0.01` and the memory of PHP-FPM and Redis to `100Mi`. |
| `ENABLE_AUTOSCALING` | `0` | Either | `1` deploys the autoscalers of PHP-FPM and the Storefront, when `deploy/parts/autoscaling.sh` is sourced. The deployment needs it set when the part is not sourced. |
| `MAX_PHP_FPM_REPLICAS` | `3` | Either | The most replicas the autoscaler of PHP-FPM runs. With `RUNNING_PRODUCTION=0` the autoscaler keeps 2 replicas. |
| `MAX_STOREFRONT_REPLICAS` | `3` | Either | The most replicas the autoscaler of the Storefront runs. With `RUNNING_PRODUCTION=0` the autoscaler keeps 2 replicas. |
| `MIN_PHP_FPM_REPLICAS` | `2` | Either | The fewest replicas the autoscaler of PHP-FPM runs. With `RUNNING_PRODUCTION=0` the autoscaler keeps 2 replicas. |
| `MIN_STOREFRONT_REPLICAS` | `2` | Either | The fewest replicas the autoscaler of the Storefront runs. With `RUNNING_PRODUCTION=0` the autoscaler keeps 2 replicas. |
| `PHP_FPM_CPU_REQUEST` | Not set | Either | The CPU request of the `php-fpm` container instead of `500m` of the manifest. Not used with `RUNNING_PRODUCTION=0` or `DOWNSCALE_RESOURCE=1`. |
| `STOREFRONT_CPU_REQUEST` | Not set | Either | The CPU request of the Storefront container instead of `500m` of the manifest. Not used with `RUNNING_PRODUCTION=0`, `DOWNSCALE_RESOURCE=1` or `STOREFRONT_ENABLED=0`. |

## Monitor the time to first byte

See [Monitor the time to first byte](../guides/ttfb-monitoring.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `TTFB_PROBES` | Not set | `deploy-project.sh` | The pages to measure, as an associative array of probe types and paths on the domain of `TTFB_PROBES_DOMAIN`. Declare it before `deploy/parts/probes.sh` is sourced, the probes are deployed only to the environment `prod`. |
| `TTFB_PROBES_DOMAIN` | `DOMAIN_HOSTNAME_1` | Either | The name of the variable with the domain the probes measure. |
| `TTFB_PROBES_ENABLED` | `1` | Either | `0` switches the probes off: none is generated, checked or deleted, and those deployed before stay. |
| `TTFB_PROBES_PROBER_URL` | Not set | Either | The address of the blackbox exporter, written to `spec.prober.url` of every probe instead of the address in the probe template. |

## Serve the domains through Cloudflare only

See [Serve the domains through Cloudflare only](../guides/cloudflare.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CLOUDFLARE_EXCLUDED_DOMAINS` | Not set | `deploy-project.sh` | The names of the variables of the domains that stay reachable directly on the origin with `USING_CLOUDFLARE=1`. |
| `USING_CLOUDFLARE` | `0` | Either | `1` makes the ingresses of every domain answer 403 to the requests that do not come through Cloudflare. The domains in `CLOUDFLARE_EXCLUDED_DOMAINS` are left out. |

## Notify Slack about deployments

See [Notify Slack about deployments](../guides/slack-notifications.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `API_TOKEN` | Not set | CI/CD variable | A GitLab token that can read the deployments of the project, used to find the commit of the last successful deployment of the environment `production`. |
| `CI_API_V4_URL` | Not set | Predefined by GitLab | The URL of the GitLab API, asked for the commit of the last successful deployment of the environment `production`. |
| `CI_COMMIT_SHA` | Not set | Predefined by GitLab | The deployed commit, where the list of changes ends. |
| `CI_JOB_URL` | Not set | Predefined by GitLab | The job the messages link to. Without it they link to `https://example.com`. |
| `CI_PROJECT_ID` | Not set | Predefined by GitLab | The GitLab project whose deployments are read. |
| `JIRA_URL` | Not set | CI/CD variable | The prefix of the links of Jira issues: an issue ID in brackets (`[ABC-123]`) in a commit message becomes a link to `JIRA_URL` followed by the ID. |
| `SLACK_CHANNEL` | Not set | CI/CD variable | The channel the deployment posts its messages to, nothing is posted without it. The start message always names production, and the changes are counted from the last successful deployment of the GitLab environment `production`. |
| `SLACK_DISABLE_CHANGES` | `0` | CI/CD variable | `1` leaves out the message with the changes. |
| `SLACK_TOKEN` | Not set | CI/CD variable | The token of the Slack app the messages are posted with. |

## Related pages

- [Installation](../getting-started/installation.md): the CI/CD variables of a new project
- [Structure of deploy-project.sh](../getting-started/deploy-project.md): where the declarations go
- [Deployment checks](deployment-checks.md): what the deployment checks in the variables
- [Resources that are no longer deployed](leftover-resources.md): what a changed variable leaves in the namespace
