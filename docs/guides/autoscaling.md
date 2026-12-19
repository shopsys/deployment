[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Autoscale PHP-FPM and the Storefront

The deployment can deploy an autoscaler for PHP-FPM (`webserver-php-fpm`) and one for the Storefront (`storefront`), which scale them by the CPU utilization of their pods.
A project wants it to run more replicas of them under load.

| At a glance | |
| --- | --- |
| **You set** | `ENABLE_AUTOSCALING`, optionally the `MIN_*` and `MAX_*` replica variables |
| **Where** | `deploy-project.sh` or CI/CD variable |
| **Default** | Off, the deployments run with 1 replica |
| **Cluster** | Resource metrics and permissions of the deployment account, see Cluster requirements below |

## Setup

Switch the autoscaling on, and change the number of replicas when the defaults do not fit.

### Switch the autoscaling on

Declare `ENABLE_AUTOSCALING` in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`:

```diff
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
      )

+     ENABLE_AUTOSCALING=true
+
      ...
```

The autoscaler of the Storefront is deployed only while the Storefront is switched on.

### Change the number of replicas

Set the variables right after `ENABLE_AUTOSCALING` when the defaults of 2 and 3 replicas do not fit:

```diff
      ENABLE_AUTOSCALING=true
+     MIN_PHP_FPM_REPLICAS=3
+     MAX_PHP_FPM_REPLICAS=6
+     MIN_STOREFRONT_REPLICAS=3
+     MAX_STOREFRONT_REPLICAS=6
```

`MIN_STOREFRONT_REPLICAS` and `MAX_STOREFRONT_REPLICAS` are not used when the Storefront is switched off.
`deploy/parts/autoscaling.sh` reads the variables, so source it in `deploy-project.sh` (see [Structure of deploy-project.sh](../getting-started/deploy-project.md)), otherwise the autoscalers keep 2 replicas.
When the part is not sourced, `ENABLE_AUTOSCALING` has to be set anyway, the deployment needs it.

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DOWNSCALE_RESOURCE` | `0` | Either | `1` lowers the resource requests as `RUNNING_PRODUCTION=0` does: the CPU of PHP-FPM, nginx, Redis, RabbitMQ and the Storefront to `0.01` and the memory of PHP-FPM and Redis to `100Mi`. |
| `ENABLE_AUTOSCALING` | `false` | Either | `true` deploys the autoscalers of PHP-FPM and the Storefront. |
| `MAX_PHP_FPM_REPLICAS` | `3` | Either | The most replicas the autoscaler of PHP-FPM runs. |
| `MAX_STOREFRONT_REPLICAS` | `3` | Either | The most replicas the autoscaler of the Storefront runs. |
| `MIN_PHP_FPM_REPLICAS` | `2` | Either | The fewest replicas the autoscaler of PHP-FPM runs. |
| `MIN_STOREFRONT_REPLICAS` | `2` | Either | The fewest replicas the autoscaler of the Storefront runs. |
| `PHP_FPM_CPU_REQUEST` | Not set | Either | The CPU request of the `php-fpm` container instead of `500m` of the manifest. |
| `STOREFRONT_CPU_REQUEST` | Not set | Either | The CPU request of the Storefront container instead of `500m` of the manifest. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The part writes the bounds into the manifests of the autoscalers.
The deployment deletes the previous autoscalers, applies the webserver and the Storefront, waits until the new containers run, and then applies the autoscalers again.
A failure to delete the previous autoscaler is skipped, a failure to apply the new one stops the deployment.

- **PHP-FPM** is scaled by the CPU utilization of its `php-fpm` container, the target is 120 % of its CPU request.
- **The Storefront** is scaled by the CPU utilization of its pods, the target is 120 % of its CPU request.
- **With `RUNNING_PRODUCTION=0`** both autoscalers keep 2 replicas whatever the variables say.
- **The CPU request** of both containers is `500m` in the manifests. `PHP_FPM_CPU_REQUEST` and `STOREFRONT_CPU_REQUEST` change it, and `DOWNSCALE_RESOURCE=1` or `RUNNING_PRODUCTION=0` lowers it to `0.01`. With either of them the two variables are ignored.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| The autoscaler of PHP-FPM cannot be applied | Deployment | Stops | `Deploy Horizontal pod autoscaler for Backend` |
| The autoscaler of the Storefront cannot be applied | Deployment | Stops | `Deploy Horizontal pod autoscaler for Storefront` |
| The previous autoscaler of PHP-FPM cannot be deleted | Deployment | Skips the deletion | `Delete previous Horizontal pod autoscaler for Backend` |
| The previous autoscaler of the Storefront cannot be deleted | Deployment | Skips the deletion | `Delete previous Horizontal pod autoscaler for Storefront` |

The log of a deployment with the autoscalers:

<!-- tests/scenarios/basic-production/expected/output.log -->
```text
Deploy new Webserver and PHP-FPM container:
    Delete previous Horizontal pod autoscaler for Backend [OK]
    Delete previous Horizontal pod autoscaler for Storefront [OK]
    Deploy Webserver and PHP-FPM container with Storefront[OK]
    Waiting for start new PHP-FPM and Storefront container (In case of fail you need to manually check what is state of application)[OK]
    Deploy Horizontal pod autoscaler for Backend [OK]
    Deploy Horizontal pod autoscaler for Storefront [OK]
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

An autoscaler deployed earlier stays in the namespace when `ENABLE_AUTOSCALING` is not `true`:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `horizontalpodautoscaler.autoscaling/storefront` | `ENABLE_AUTOSCALING` is not `true` while the Storefront is switched on | Nothing |
| `horizontalpodautoscaler.autoscaling/webserver-php-fpm` | `ENABLE_AUTOSCALING` is not `true` | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<details>
<summary>Cluster requirements</summary>

Clusters operated by the maintainers of this package meet these requirements.

The cluster needs:

- **Resource metrics** of pods and of their containers in the Metrics API (usually served by [metrics-server](https://github.com/kubernetes-sigs/metrics-server)), because the autoscalers use the CPU metrics `Resource` (Storefront) and `ContainerResource` (PHP-FPM), see [Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- **Permissions of the deployment account** on `horizontalpodautoscalers` in the namespace of the project: `get`, `create`, `patch` and `delete`

To check it:

```bash
kubectl get --raw "/apis/metrics.k8s.io/v1beta1/namespaces/<namespace>/pods"
kubectl auth can-i create horizontalpodautoscalers.autoscaling --namespace=<namespace>
kubectl auth can-i delete horizontalpodautoscalers.autoscaling --namespace=<namespace>
```

</details>

## Related pages

- [Structure of deploy-project.sh](../getting-started/deploy-project.md): the order of the parts
- [Configure the components](components.md): switching off the Storefront
- [Autoscale consumers by queue backlog](consumer-autoscaling.md): the autoscalers of consumers
