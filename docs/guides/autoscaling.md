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
`deploy/parts/autoscaling.sh` deploys the autoscalers and reads the variables, so source it in `deploy-project.sh` (see [Structure of deploy-project.sh](../getting-started/deploy-project.md)), otherwise no autoscaler is deployed.
When the part is not sourced, `ENABLE_AUTOSCALING` has to be set anyway, the deployment needs it.

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DOWNSCALE_RESOURCE` | `0` | Either | `1` lowers the resource requests as `RUNNING_PRODUCTION=0` does: the CPU of PHP-FPM, nginx, Redis, RabbitMQ and the Storefront to `0.01` and the memory of PHP-FPM and Redis to `100Mi`. |
| `ENABLE_AUTOSCALING` | `false` | Either | `true` deploys the autoscalers of PHP-FPM and the Storefront, when `deploy/parts/autoscaling.sh` is sourced. |
| `MAX_PHP_FPM_REPLICAS` | `3` | Either | The most replicas the autoscaler of PHP-FPM runs. |
| `MAX_STOREFRONT_REPLICAS` | `3` | Either | The most replicas the autoscaler of the Storefront runs. |
| `MIN_PHP_FPM_REPLICAS` | `2` | Either | The fewest replicas the autoscaler of PHP-FPM runs. |
| `MIN_STOREFRONT_REPLICAS` | `2` | Either | The fewest replicas the autoscaler of the Storefront runs. |
| `PHP_FPM_CPU_REQUEST` | Not set | Either | The CPU request of the `php-fpm` container instead of `500m` of the manifest. |
| `STOREFRONT_CPU_REQUEST` | Not set | Either | The CPU request of the Storefront container instead of `500m` of the manifest. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The part writes the bounds into the manifests of the autoscalers, removes `replicas` from the two deployments and adds the autoscalers to the webserver kustomization.
The autoscalers are applied together with the deployments, so a deployment does not change the number of pods, and an autoscaler the cluster refuses stops the step `Deploy Webserver and PHP-FPM container`.

- **PHP-FPM** is scaled by the CPU utilization of its `php-fpm` container, the target is 120 % of its CPU request.
- **The Storefront** is scaled by the CPU use of its pods, the target is an average of `600m` per pod whatever `STOREFRONT_CPU_REQUEST` is, because a Storefront pod is one process and uses about one core.
- **Scaling up** adds a pod only when the load lasts, for 30 seconds (Storefront) or 60 seconds (PHP-FPM).
- **With `RUNNING_PRODUCTION=0`** both autoscalers keep 2 replicas whatever the variables say.
- **Scaling down** waits for a stabilization window of 600 seconds and removes at most 30 % of the pods per minute.
- **A rollout** replaces the pods at their full number, a quarter at a time, so a rollout of many pods takes several steps.
- **The CPU request** of both containers is `500m` in the manifests. `PHP_FPM_CPU_REQUEST` and `STOREFRONT_CPU_REQUEST` change it (only `PHP_FPM_CPU_REQUEST` moves the threshold of an autoscaler), and `DOWNSCALE_RESOURCE=1` or `RUNNING_PRODUCTION=0` lowers it to `0.01`. With either of them the two variables are ignored.

An autoscaler deployed earlier stays in the namespace when `ENABLE_AUTOSCALING` is not `true`, the deployment reports it at its end and does not delete it:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `horizontalpodautoscaler.autoscaling/storefront` | `ENABLE_AUTOSCALING` is not `true` while the Storefront is switched on | Reports it |
| `horizontalpodautoscaler.autoscaling/webserver-php-fpm` | `ENABLE_AUTOSCALING` is not `true` | Reports it |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<details>
<summary>Cluster requirements</summary>

Clusters operated by the maintainers of this package meet these requirements.

The cluster needs:

- **Resource metrics** of pods and of their containers in the Metrics API (usually served by [metrics-server](https://github.com/kubernetes-sigs/metrics-server)), because the autoscalers use the CPU metrics `Resource` (Storefront) and `ContainerResource` (PHP-FPM), see [Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- **Permissions of the deployment account** on `horizontalpodautoscalers` in the namespace of the project: `get`, `create` and `patch`

To check it:

```bash
kubectl get --raw "/apis/metrics.k8s.io/v1beta1/namespaces/<namespace>/pods"
kubectl auth can-i create horizontalpodautoscalers.autoscaling --namespace=<namespace>
```

</details>

## Related pages

- [Structure of deploy-project.sh](../getting-started/deploy-project.md): the order of the parts
- [Configure the components](components.md): switching off the Storefront
- [Autoscale consumers by queue backlog](consumer-autoscaling.md): the autoscalers of consumers
