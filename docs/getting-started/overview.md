[Documentation](../../README.md#documentation) / [Getting started](../../README.md#getting-started)

# Overview

The package deploys a Shopsys Platform application to a Kubernetes namespace from a GitLab CI job.
This page lists what is deployed, the steps of a deployment and the terms the rest of the documentation uses.

## What the package deploys

Everything is deployed to one namespace named by `PROJECT_NAME`.
The components that can be switched off are described in [Configure the components](../guides/components.md).

| Component | Kubernetes resources | Can be switched off |
| --- | --- | --- |
| PHP-FPM and nginx | `Deployment` `webserver-php-fpm` (containers `php-fpm` and `webserver`), `Service` `webserver-php-fpm`, one `Ingress` per domain (`eshop-domain-<index>`), `Ingress` `eshop-mcp`, `ConfigMap`s of nginx and PHP | No |
| Storefront | `Deployment` and `Service` `storefront` | Yes, `STOREFRONT_ENABLED=0` |
| Redis | `Deployment` `redis` (containers `redis` and `redis-exporter`), `Service` `redis`, `ConfigMap`s `redis` and `redis-health` | No |
| RabbitMQ | `StatefulSet` and `Service` `rabbitmq`, `Ingress` `rabbitmq-domain` of its management | Yes, `RABBITMQ_ENABLED=0` |
| Gotenberg | `Deployment` and `Service` `gotenberg` | Yes, `GOTENBERG_ENABLED=0` |
| Cron | `Deployment` `cron`, `ConfigMap`s `cron-env` and `cron-list` | No |
| Consumers | `Deployment` `consumer-<name>` for every consumer, and a `HorizontalPodAutoscaler` `consumer-<name>` for every autoscaled one | No |
| Migration job | `Job` `migrate-application`, applied together with Redis, RabbitMQ, Gotenberg and the consumers | No |
| Autoscalers | `HorizontalPodAutoscaler` `webserver-php-fpm` and `storefront`, only with `ENABLE_AUTOSCALING=true` | No |
| TTFB probes | `Probe` `ttfb-<type>` for every page you list, only in the environment `prod` | Yes, `TTFB_PROBES_ENABLED=0` |
| Namespace and secrets | `Namespace`, the secrets `dockerregistry`, `fe-api-keys` and, on domains with HTTP auth, `http-auth` | No |

## How a deployment runs

A deployment is one run of `deploy-project.sh deploy` in the deploy job.
The merge runs first, in the build of the image of the application, after `composer install` ([`Dockerfile` of project-base](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/docker/php-fpm/Dockerfile)), and the deploy job copies its result out of the image in `var/`.
The stages are the ones named in [Deployment checks](../reference/deployment-checks.md#stages).

1. **Merge**: `deploy-project.sh merge` copies `kubernetes/` of the package to `CONFIGURATION_TARGET_PATH` and `orchestration/kubernetes/` of the project over it, copies `deploy/` of the package to `DEPLOY_TARGET_PATH` and creates the deployments of the consumers from `DEFAULT_CONSUMERS`.
2. **Preparation**: `deploy-project.sh deploy` sources the parts one by one. Each part prints a `Prepare ...` line and edits the copied manifests, nothing is deployed.
3. **Validation**: `deploy/parts/deploy.sh` checks the required variables, that every kustomization builds, that no image keeps a placeholder that was not replaced (a placeholder elsewhere is reported as a warning) and that no resource of a switched off component is deployed. A stop leaves nothing deployed.
4. **Cluster check**: the deployment sends the Slack start message when `SLACK_CHANNEL` is set, creates the namespace and recreates the secret of the registry and, on a project with HTTP auth, the secret of the HTTP auth. It generates the keys of the FE API once, lowers the resource requests when `RUNNING_PRODUCTION=0` or `DOWNSCALE_RESOURCE=1` and dry-runs the autoscalers of consumers and the TTFB probes.
5. **Deployment**: when a cron pod is running (not in a first deployment), the deployment locks the crons and waits until the running cron jobs are done. Then it runs the migration job, which is applied with Redis, RabbitMQ, Gotenberg and the consumers. The migration job of a continuous deployment turns the maintenance page on when there are migrations to run, the first deployment does not.
6. **Deployment**: when the migration job succeeds, the cron is deployed, then the webserver kustomization (PHP-FPM, nginx, the Storefront, the ingresses and the probes). With `ENABLE_AUTOSCALING=true` the autoscalers of PHP-FPM and the Storefront are deleted before and applied again after the rollout, which the deployment waits for. The TTFB probes that are no longer configured are deleted right after the webserver is applied.
7. **End**: the deployment always turns the maintenance page off, cleans the old Redis keys and the cache of the Storefront and runs the Phing target `build-deploy-part-3-non-blocking` when the application has it.
8. **End**: the deployment checks that every domain answers, reports the resources of earlier deployments that this deployment does not deploy (see [Resources that are no longer deployed](../reference/leftover-resources.md)) and sends the Slack end message.

When the migration job fails, the deployment restarts the cron pod, turns the maintenance page off, prints the log of the job and stops.
When the new pods do not become ready, the deployment stops before the maintenance page is turned off and the state of the application has to be checked by hand.

The log of a deployment shows the stages as lines ending with `[OK]`, `[SKIP]` or `[ERROR]`:

<!-- tests/scenarios/basic-production/expected/output.log -->
```text
Prepare Domains [OK]
Prepare RabbitMQ management domain [OK]
Prepare Consumers [SKIP]
Prepare environment variables [OK]
Prepare Kubernetes variables [OK]
Prepare Cron [OK]
Prepare Autoscaling [OK]
...
Prepare namespace to run project:
    Create namespace [SKIP]
    Delete secret for docker registry [OK]
    Create new secret for docker registry [OK]
Lock crons to prevent run next iteration [OK]
Waiting until all cron instances are done [OK]
Migrate Application (database migrations, elasticsearch migrations, ...):
    Delete previous migration pod [OK]
    Apply configuration [OK]
    Waiting for migrate application [OK]
...
Deploy new cron container [OK]
Deploy new Webserver and PHP-FPM container:
    Delete previous Horizontal pod autoscaler for Backend [OK]
    Delete previous Horizontal pod autoscaler for Storefront [OK]
    Deploy Webserver and PHP-FPM container with Storefront[OK]
    Waiting for start new PHP-FPM and Storefront container (In case of fail you need to manually check what is state of application)[OK]
    Deploy Horizontal pod autoscaler for Backend [OK]
    Deploy Horizontal pod autoscaler for Storefront [OK]
Disable maintenance page [OK]
Clean old redis keys [OK]
Clean storefront cache (queries and translations) [OK]
```

Every check of these stages, and what it does when it fails, is listed in [Deployment checks](../reference/deployment-checks.md).

## Terms

| Term | Meaning |
| --- | --- |
| package | `shopsys/deployment`, installed by Composer |
| project | the application that installs the package |
| application root | the directory with `deploy/` and `orchestration/` (`app/` in project-base), every path in the documentation is relative to it |
| deployment | one run of `deploy-project.sh deploy` |
| environment | one deployed instance of the project, the second dash-separated part of `PROJECT_NAME` (`prod` in `myproject-prod`) |
| CI/CD variable | a variable set in GitLab, Settings > CI/CD > Variables |
| environment variable | a variable given to a container |
| part | a script in `deploy/parts/`, sourced by `deploy-project.sh` |
| component | the Storefront, RabbitMQ or Gotenberg, which can be switched off |
| switch on, switch off | set a `*_ENABLED` switch to `1` or `0` |
| consumer | a Symfony Messenger worker deployed as `consumer-<name>` |
| autoscaler | a `HorizontalPodAutoscaler` |
| deployment account | the Kubernetes user of `KUBE_CONFIG` the deployment runs as |

## Related pages

- [Installation](installation.md): install the package and deploy for the first time
- [Structure of deploy-project.sh](deploy-project.md): the file that runs the deployment
- [Deployment checks](../reference/deployment-checks.md): what stops a deployment
- [Variables](../reference/variables.md): every variable in one place
