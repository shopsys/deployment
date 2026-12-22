[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Configure the components

The Storefront, RabbitMQ and Gotenberg are components the deployment deploys by default, each of them can be switched off.
A project switches off a component it does not use, publishes the RabbitMQ management on a domain and sets the versions of the images of the components.

| At a glance | |
| --- | --- |
| **You set** | `STOREFRONT_ENABLED`, `RABBITMQ_ENABLED`, `GOTENBERG_ENABLED`, `RABBITMQ_DOMAIN_HOSTNAME`, `RABBITMQ_IP_WHITELIST`, `NGINX_VERSION`, `REDIS_VERSION`, `REDIS_EXPORTER_VERSION`, `RABBITMQ_VERSION`, `GOTENBERG_VERSION`, the `source` of `deploy/parts/domain-rabbitmq-management.sh` |
| **Where** | `deploy-project.sh`, CI/CD variable |
| **Default** | All components are deployed, the RabbitMQ management is not published |
| **Cluster** | Nothing extra |

## Setup

Switch off a component, publish the RabbitMQ management or set the versions of the images.

### Switch off a component

Switch off the components the project does not use, e.g. an older application whose front end is rendered by the application itself has no Storefront.
A switch is read when the project is deployed, so it can be set in `deploy-project.sh` or as a CI/CD variable.

1. Set the switches in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`:

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
         )

   +     STOREFRONT_ENABLED=0
   +     RABBITMQ_ENABLED=0
   +     GOTENBERG_ENABLED=0
   +
         ...
   ```

2. Check the configuration of the project that still relies on the component, the files and the variables listed below.

A switch is `1` (the default) or `0`, the other accepted values are listed in [Variables](../reference/variables.md).
Nothing is deployed for a switched off component, and the deployment does not wait for it, scale it, configure it or clean it:

| Switch | Not deployed | Also |
| --- | --- | --- |
| `STOREFRONT_ENABLED=0` | the Storefront `Deployment`, `Service`, `PodDisruptionBudget` and autoscaler | The deployment waits only for PHP-FPM and does not clean the cache of the Storefront (`clean-redis-storefront`). `STOREFRONT_ENVIRONMENT_VARIABLES`, `STOREFRONT_CPU_REQUEST`, `MIN_STOREFRONT_REPLICAS` and `MAX_STOREFRONT_REPLICAS` are not used. |
| `RABBITMQ_ENABLED=0` | the RabbitMQ `StatefulSet`, `Service` and the management `Ingress` | `deploy/parts/domain-rabbitmq-management.sh` does nothing. The consumers are deployed, their transports have to use another broker, e.g. `doctrine://default`. |
| `GOTENBERG_ENABLED=0` | the Gotenberg `Deployment` and `Service` | Nothing. |

What the project has to change:

- **`orchestration/kubernetes/configmap/nginx.yaml`**: without the Storefront it must not proxy to `storefront:3000`, as the upstream `storefront-upstream` of the [`nginx.yaml` of project-base](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/orchestration/kubernetes/configmap/nginx.yaml) does. nginx does not start when it cannot resolve the host of an upstream, and it runs in the pod of PHP-FPM, so the new pods never become ready and the deployment fails after the migrations. It may seem to work while the `storefront` service of an earlier deployment still exists, change it before you delete the Storefront that stayed behind.
- **`VARS` in `deploy-project.sh`**: every variable listed there has to be set, so remove the placeholders of a switched off component: `STOREFRONT_TAG` without the Storefront, `RABBITMQ_DEFAULT_USER`, `RABBITMQ_DEFAULT_PASS` and `RABBITMQ_IP_WHITELIST` without RabbitMQ. The CI/CD variables are not needed either.
- **`ENVIRONMENT_VARIABLES`**: a variable must not point at the host `rabbitmq` or `gotenberg` of a switched off component. The deployment warns about it, but it does not stop, the host may be provided otherwise.
- **Overridden `kustomization.yaml` files**: the manifests of a switched off component are removed from them when they are listed under the paths of the package, e.g. `../../deployments/storefront.yaml`. A kustomization that deploys a resource of the component in another way stops the deployment.
- **Patches**: a patch of a resource of a switched off component is not applied and the deployment lists it, see [Customize the manifests](customizing-manifests.md).
- **A fork or a patch of `deploy/parts/deploy.sh`**, or an overridden kustomization, that only removes a component, can be dropped. `USING_STOREFRONT` of the former deployment is not used, the deployment warns when it is set.

### Publish the RabbitMQ management

The management of RabbitMQ is published on `rabbitmq.<value of DOMAIN_HOSTNAME_1>`, or on the hostname set in `RABBITMQ_DOMAIN_HOSTNAME`.
You sign in with `RABBITMQ_DEFAULT_USER` and `RABBITMQ_DEFAULT_PASS`.

1. Source the part before `deploy/parts/kubernetes-variables.sh` in `deploy-project.sh`:

   ```diff
         source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
   +     source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
         source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
   ```

2. Set `RABBITMQ_DOMAIN_HOSTNAME` to publish the management on another hostname than `rabbitmq.<value of DOMAIN_HOSTNAME_1>`, e.g. `rabbitmq.example.com`. Set it when the value of `DOMAIN_HOSTNAME_1` contains a path, the hostname is built from the whole value.
3. Set the CI/CD variable `RABBITMQ_IP_WHITELIST` to restrict the access to addresses or ranges, separated by commas, e.g. `192.0.2.10,198.51.100.0/24`. It is listed in `VARS` of project-base, so an empty value stops the deployment: to let every address reach the management, remove `RABBITMQ_IP_WHITELIST` from `VARS` instead.

### Set the versions of the images

Each variable holds the whole image, the repository and the tag.
Set another version to fix a vulnerability before a new version of the package is released, or to stay on a version the project is tested with.

Declare the variables in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`, or set them as CI/CD variables, which needs no change of the code:

```diff
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
      )

+     NGINX_VERSION='nginx:1.31.2-alpine'
+     REDIS_EXPORTER_VERSION='oliver006/redis_exporter:v1.67.0'
+
      ...
```

A variable that is not set uses the default of the installed version of the package, so the defaults change when the package is upgraded.
The variables have no effect on a manifest the project overrides with the image written directly in it.

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `GOTENBERG_ENABLED` | `1` | Either | `0` switches Gotenberg off, it is not deployed. |
| `GOTENBERG_VERSION` | `gotenberg/gotenberg:8` | Either | The image of Gotenberg, repository and tag. |
| `NGINX_VERSION` | `nginx:1.31-alpine` | Either | The image of nginx in the PHP-FPM pod, repository and tag. |
| `RABBITMQ_DEFAULT_PASS` | Required | CI/CD variable | The password of `RABBITMQ_DEFAULT_USER`, written to the `{{RABBITMQ_DEFAULT_PASS}}` placeholder when it is listed in `VARS`. |
| `RABBITMQ_DEFAULT_USER` | Required | CI/CD variable | The user of RabbitMQ and its management, written to the `{{RABBITMQ_DEFAULT_USER}}` placeholder when it is listed in `VARS`. |
| `RABBITMQ_DOMAIN_HOSTNAME` | `rabbitmq.${DOMAIN_HOSTNAME_1}` | Either | The hostname `deploy/parts/domain-rabbitmq-management.sh` publishes the RabbitMQ management on. |
| `RABBITMQ_ENABLED` | `1` | Either | `0` switches RabbitMQ off, it is not deployed and its management is not published. |
| `RABBITMQ_IP_WHITELIST` | Required | CI/CD variable | Comma-separated addresses or ranges allowed to reach the RabbitMQ management. |
| `RABBITMQ_VERSION` | `rabbitmq:4.1-management-alpine` | Either | The image of RabbitMQ, repository and tag. |
| `REDIS_EXPORTER_VERSION` | `oliver006/redis_exporter` | Either | The image of the Redis exporter in the Redis pod, repository and tag. |
| `REDIS_VERSION` | `redis:7.4-alpine` | Either | The image of Redis, repository and tag. |
| `STOREFRONT_ENABLED` | `1` | Either | `0` switches the Storefront off, it is not deployed, waited for, scaled or cleaned. |
| `USING_STOREFRONT` | Not set | Either | Not used by the package, the deployment warns when it is set. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The part `deploy/parts/kubernetes-variables.sh` removes the manifests of a switched off component from the kustomizations, also from overridden ones, and the later steps skip the component.
The manifests stay in place, so scripts of the project that edit them keep working.
A switch with a value that is not accepted stops the deployment while the parts prepare the manifests.

- **RabbitMQ management**: without the part `domain-rabbitmq-management.sh` the management is not published. Its `Ingress` has no hostname then, it would be a catch-all of the ingress class, so the deployment removes it from the webserver kustomization, also from an overridden one that lists it as `../../ingress/ingress-rabbitmq.yaml`. An `Ingress` without a hostname that remains in a kustomization stops the deployment.
- **RabbitMQ storage**: RabbitMQ keeps its data on a persistent volume of the storage class every installation needs, see [Installation](../getting-started/installation.md).
- **Images**: the variables are written to the `{{<NAME>}}` placeholders of the manifests of nginx, Redis, the Redis exporter, RabbitMQ and Gotenberg.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A component switch is not one of the accepted values | Preparation | Stops | `<COMPONENT>_ENABLED has to be 1, true or yes, or 0, false or no, "<value>" given` |
| A patch patches only resources that are not deployed | Preparation | Skips the patch | `orchestration/kubernetes/patches/<directory>/<file> is not applied, it patches resources that are not deployed: <resources>` |
| A patch patches resources that are not deployed together with other resources | Preparation | Stops | `orchestration/kubernetes/patches/<directory>/<file> patches resources that are not deployed (<resources>) together with other resources, it can be applied only as a whole.` |
| RabbitMQ is switched off | Preparation | Skips the part | `Prepare RabbitMQ management domain` |
| The RabbitMQ management has no hostname | Preparation | Skips the management `Ingress` | `The RabbitMQ management is not published, its Ingress has no hostname: source deploy/parts/domain-rabbitmq-management.sh before deploy/parts/kubernetes-variables.sh to publish it` |
| `USING_STOREFRONT` is set | Preparation | Warns | `USING_STOREFRONT is not used anymore, remove it (STOREFRONT_ENABLED=0 switches the Storefront off).` |
| `USING_STOREFRONT=false` is set while the Storefront is switched on | Preparation | Warns | `USING_STOREFRONT is not used anymore, the Storefront is deployed.` |
| A kustomization deploys a resource of a switched off component | Validation | Stops | `<COMPONENT>_ENABLED=0, but the <configuration> still deploys <resource> (e.g. an overridden kustomization.yaml listing it under another path, or a manifest of the project).` |
| A kustomization deploys the RabbitMQ management `Ingress` without a hostname | Validation | Stops | `The <configuration> contains the RabbitMQ management Ingress (rabbitmq-domain) without a hostname, it would be a catch-all of the ingress class.` |
| Environment variables point at a switched off Gotenberg | Validation | Warns | `GOTENBERG_ENABLED=0, but the environment variables <names> point at the Gotenberg of the project (the host gotenberg), which is not deployed.` |
| Environment variables point at a switched off RabbitMQ | Validation | Warns | `RABBITMQ_ENABLED=0, but the environment variables <names> point at the RabbitMQ of the project (the host rabbitmq), which is not deployed.` |
| The webserver kustomization refers to a switched off Storefront | Validation | Warns | `STOREFRONT_ENABLED=0, but the kustomization webserver refers to storefront:3000 (e.g. an upstream in orchestration/kubernetes/configmap/nginx.yaml).` |
| The namespace holds resources of earlier deployments that this deployment does not apply | End | Warns | `The namespace still contains resources of earlier deployments that this deployment does not deploy:` |

The log of a deployment with a value of a switch that is not accepted:

<!-- tests/scenarios/invalid-component-switch/expected/output.log -->
```text
Prepare Domains [OK]
Prepare RabbitMQ management domain [OK]
Prepare Consumers [SKIP]
Prepare environment variables [ERROR] STOREFRONT_ENABLED has to be 1, true or yes, or 0, false or no, "off" given
```

The log of a deployment without the Storefront, whose patch of the Storefront is not applied and whose Storefront from an earlier deployment stays in the namespace:

<!-- tests/scenarios/without-storefront/expected/output.log -->
```text
Prepare Kubernetes variables [OK]
[WARNING] USING_STOREFRONT is not used anymore, remove it (STOREFRONT_ENABLED=0 switches the Storefront off).
    orchestration/kubernetes/patches/webserver/storefront-translations-init-container.yaml is not applied, it patches resources that are not deployed: Deployment/storefront
...
[WARNING] The namespace still contains resources of earlier deployments that this deployment does not deploy:
    deployment.apps/storefront
    service/storefront
    poddisruptionbudget.policy/storefront
    horizontalpodautoscaler.autoscaling/storefront
They are not deleted automatically. Delete them once they are not needed:
    kubectl delete --namespace=myproject-production deployment.apps/storefront service/storefront poddisruptionbudget.policy/storefront horizontalpodautoscaler.autoscaling/storefront
See https://github.com/shopsys/deployment/blob/HEAD/docs/reference/leftover-resources.md
```

The log of a deployment without RabbitMQ and Gotenberg, whose environment variables still point at Gotenberg:

<!-- tests/scenarios/without-rabbitmq-and-gotenberg/expected/output.log -->
```text
Prepare RabbitMQ management domain [SKIP]
...
[WARNING] GOTENBERG_ENABLED=0, but the environment variables GOTENBERG_DSN point at the Gotenberg of the project (the host gotenberg), which is not deployed. Change them, unless the host is provided otherwise.
```

The log of a deployment of a project that does not source the part of the RabbitMQ management:

<!-- tests/scenarios/rabbitmq-management-not-published/expected/output.log -->
```text
Prepare Kubernetes variables [OK]
    The RabbitMQ management is not published, its Ingress has no hostname: source deploy/parts/domain-rabbitmq-management.sh before deploy/parts/kubernetes-variables.sh to publish it
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

Switching a component off on an existing environment does not delete what an earlier deployment deployed.
The deployment reports these resources at its end with the command that deletes them, and never deletes them:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `deployment.apps/gotenberg` | `GOTENBERG_ENABLED=0` | Reports it |
| `deployment.apps/storefront` | `STOREFRONT_ENABLED=0` | Reports it |
| `horizontalpodautoscaler.autoscaling/storefront` | `STOREFRONT_ENABLED=0` | Reports it |
| `ingress.networking.k8s.io/rabbitmq-domain` | `RABBITMQ_ENABLED=0`, or RabbitMQ is switched on and `deploy/parts/domain-rabbitmq-management.sh` is not sourced | Reports it |
| `persistentvolumeclaim/rabbitmq-data-rabbitmq-0` | `RABBITMQ_ENABLED=0`, the claim holds the messages that were not consumed yet | Reports it |
| `poddisruptionbudget.policy/storefront` | `STOREFRONT_ENABLED=0` | Reports it |
| `service/gotenberg` | `GOTENBERG_ENABLED=0` | Reports it |
| `service/rabbitmq` | `RABBITMQ_ENABLED=0` | Reports it |
| `service/storefront` | `STOREFRONT_ENABLED=0` | Reports it |
| `statefulset.apps/rabbitmq` | `RABBITMQ_ENABLED=0` | Reports it |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

> [!WARNING]
> The persistent volume claim `rabbitmq-data-rabbitmq-0` holds the messages of RabbitMQ that were not consumed yet. Make sure the queues are empty before you delete it.

## Related pages

- [Declare consumers](consumers.md): consumers without RabbitMQ
- [Autoscale consumers by queue backlog](consumer-autoscaling.md): the backlog of RabbitMQ queues
- [Customize the manifests](customizing-manifests.md): patches of a switched off component
- [Restrict access to the domains](access.md): whitelists of addresses
- [Resources that are no longer deployed](../reference/leftover-resources.md): what a switched off component leaves behind
