[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Autoscale consumers by queue backlog

A consumer with an `autoscaling` block in `deploy/consumers.yaml` gets an autoscaler that scales it by the count of ready messages in its RabbitMQ queues instead of running a static number of replicas.
A project wants it to run few pods while the queues are empty and many while they are full, down to zero pods.

| At a glance | |
| --- | --- |
| **You set** | `ENABLE_CONSUMER_AUTOSCALING`, the `autoscaling` block of a consumer in `deploy/consumers.yaml` |
| **Where** | `deploy-project.sh` or CI/CD variable, `deploy/consumers.yaml` |
| **Default** | Off, every consumer runs with its static `replicas` |
| **Cluster** | The external metric `rabbitmq_queue_backlog` and permissions of the deployment account, see Cluster requirements below |

## Setup

Autoscale a consumer or scale it to zero, the consumers have to be declared in `deploy/consumers.yaml`, see [Declare consumers](consumers.md#declare-consumers-in-consumersyaml).

### Autoscale a consumer

1. Add the `autoscaling` block to the consumer in `deploy/consumers.yaml`:

   ```yaml
   # deploy/consumers.yaml
   consumers:
       -   name: product-recalculation
           transports: [product_recalculation_priority_high, product_recalculation_priority_regular]
           replicas: 1
           autoscaling:
               minReplicas: 1
               maxReplicas: 8
               threshold: 500
   ```

2. Switch the autoscaling on in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`, or as a CI/CD variable of the environments that should scale (for example production only):

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
         )

   +     ENABLE_CONSUMER_AUTOSCALING=true
   +
         ...
   ```

3. After the deployment, check that the autoscaler reads the metric:

   ```bash
   kubectl describe hpa consumer-<name> --namespace=<namespace>
   ```

   When the metric is not available (the adapter has no rule for it, or the series does not exist), the condition `ScalingActive` is `False` with the reason `FailedGetExternalMetric`, and a warning event of the same reason is recorded.
   The autoscaler then scales in neither direction: the consumer keeps its replica count, which is only raised to `minReplicas` or lowered to `maxReplicas`.
   The deployment passes, because it does not check the metric.

The variable decides what the deployment does:

- **`true`**: an autoscaler is deployed for every consumer with an `autoscaling` block and `replicas` is left out of its deployment, so the autoscaler owns the replica count
- **`false`**: every consumer runs with its static `replicas`, so the variable works as a kill switch

`threshold` is the target count of ready messages per pod.
A useful rule of thumb is the count of messages one pod processes in about a minute (per-pod throughput times 60 seconds).
With a threshold of `500` and 2000 ready messages the autoscaler runs 4 pods, with an empty queue it scales down to `minReplicas`.
Queues filled in batches (tens of thousands of messages at once) reach `maxReplicas` right away with any reasonable threshold, so `maxReplicas` is what matters there.

> [!NOTE]
> The first deployment of a consumer with an autoscaler (after switching the autoscaling on or adding its `autoscaling` block) drops it to 1 replica, because `replicas` is removed from a deployment that was applied with a static count.
> The other pods are terminated (each gets up to 300 seconds to finish its current message), then the autoscaler sets the count from the backlog, not from the previous static `replicas`.
> Later deployments keep the replicas set by the autoscaler.

### Scale a consumer to zero

Set `autoscaling.minReplicas` to `0`.
All pods of the consumer stop while its queues are empty and the first one starts when a message arrives.

- It needs the `HPAScaleToZero` [feature gate](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/) of Kubernetes and an Object or External metric, which the autoscalers of the package use (`external` in `kubernetes/manifest-templates/consumer-hpa.template.yaml`), see Cluster requirements below. Without the gate the API server refuses the autoscaler with `spec.minReplicas: Invalid value: 0: must be greater than or equal to 1`, and the check `Check Horizontal pod autoscalers of consumers` stops the deployment before the crons are locked, see [Deployment checks](../reference/deployment-checks.md#autoscale-consumers-by-queue-backlog).
- With an empty queue even the last pod is stopped by the scale-down, at the earliest after the 5 minutes of stabilization and possibly in the middle of a message. Do not use `0` for consumers whose messages take longer than a few minutes.
- A consumer scaled to zero stays at zero while the metric is not available.

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `ENABLE_CONSUMER_AUTOSCALING` | `false` | Either | `true` deploys an autoscaler for every consumer with an `autoscaling` block in `deploy/consumers.yaml`, `false` runs every consumer with its static `replicas`. |

All variables are listed in [Variables](../reference/variables.md).
The keys of the `autoscaling` block are described in [Declare consumers](consumers.md#options).

## What happens during the deployment

The deployment generates an autoscaler (`autoscaling/v2`) for every consumer with an `autoscaling` block, over the external metric `rabbitmq_queue_backlog` (ready messages only), summed over all `queues` of the consumer.
An existing autoscaler is updated in place.
The autoscaler of a consumer that lost its `autoscaling` block, was renamed or removed, or of an environment where `ENABLE_CONSUMER_AUTOSCALING` is back to `false`, is deleted right before the configuration is applied, because `kubectl apply` does not prune.
A deployment that stops earlier never touches them.

Before the crons are locked, the deployment of a project with `deploy/consumers.yaml` checks that it can list the autoscalers and delete the stale ones, and lets the API server validate the generated ones (`kubectl apply --dry-run=server`).
An autoscaler the cluster would reject, or a missing permission, stops the deployment while only the namespace and its secrets are prepared: the crons are not locked and nothing of the application is changed.

The autoscaler behaves as the template says:

- **Scale up** starts without a stabilization window and adds at most 100 % of the pods or 4 pods, whichever is more, every 30 seconds.
- **Scale down** starts after 5 minutes of stabilization and removes at most 1 pod per 2 minutes.
- **The metric** is as old as the scrape interval of Prometheus, so expect the autoscaler to react after 1 to 2 minutes.
- **Only ready messages** are counted: the messages waiting for a retry in the `delay_*` queues of Symfony Messenger and the messages the workers are handling are not.
- **A scale-down** does not know which worker is busy: the removed pod may be in the middle of a message and gets `terminationGracePeriodSeconds` (300 seconds) to finish it. Do not autoscale consumers whose messages take longer than that.

The scaling behavior and the metric name live in `kubernetes/manifest-templates/consumer-hpa.template.yaml` and can be overridden in `orchestration/kubernetes/manifest-templates/` as any other manifest, see [Customize the manifests](customizing-manifests.md).
Keep the label `consumer-autoscaling: "true"` in an overridden template: the deployment recognizes the autoscalers it manages, and deletes the stale ones, by it.

> [!WARNING]
> The autoscalers are cleaned up only while `deploy/consumers.yaml` exists.
> Before removing the file, deploy once with `ENABLE_CONSUMER_AUTOSCALING=false`, or delete the autoscalers yourself with `kubectl delete hpa --namespace=<namespace> -l consumer-autoscaling=true`, otherwise they keep overriding the static replicas.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| `ENABLE_CONSUMER_AUTOSCALING` is not `true` or `false` | Preparation | Stops | `ENABLE_CONSUMER_AUTOSCALING must be true or false, got '<value>'` |
| Consumers are autoscaled while RabbitMQ is switched off | Validation | Warns | `RABBITMQ_ENABLED=0, but consumers are autoscaled by the backlog of the queues of the RabbitMQ of the project, which is not deployed.` |
| The cluster refuses the autoscalers of consumers, their listing or their deletion | Cluster check | Stops | `Check Horizontal pod autoscalers of consumers` |
| The autoscalers of consumers that are not autoscaled any more cannot be deleted | Deployment | Stops | `Delete Horizontal pod autoscalers of consumers no longer autoscaled` |

The log of a deployment with autoscaled consumers:

<!-- tests/scenarios/consumer-autoscaling/expected/output.log -->
```text
Prepare Consumers [OK]
...
Check Horizontal pod autoscalers of consumers [OK]
Lock crons to prevent run next iteration [OK]
Waiting until all cron instances are done [OK]
Migrate Application (database migrations, elasticsearch migrations, ...):
    Delete previous migration pod [OK]
    Delete Horizontal pod autoscalers of consumers no longer autoscaled [OK]
    Apply configuration [OK]
    Waiting for migrate application [OK]
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

The deployment deletes the autoscaler of a consumer that is not autoscaled, and leaves it when `deploy/consumers.yaml` is removed:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `horizontalpodautoscaler.autoscaling/consumer-<name>` | `deploy/consumers.yaml` exists and the consumer loses its `autoscaling` block, is renamed or removed, or `ENABLE_CONSUMER_AUTOSCALING` is `false` | Deletes it |
| `horizontalpodautoscaler.autoscaling/consumer-<name>` | `deploy/consumers.yaml` is removed | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<details>
<summary>Cluster requirements</summary>

Clusters operated by the maintainers of this package meet these requirements.

The cluster needs:

- **The external metric `rabbitmq_queue_backlog`** in the External Metrics API: the count of ready messages of a queue, with the label `queue`, limited to the namespace of the project. It is not a part of this package, and without it the autoscalers do not scale
- **The `HPAScaleToZero` feature gate**, needed only to scale a consumer to zero (`autoscaling.minReplicas: 0`). It is off by default up to Kubernetes 1.36 and on by default since 1.37. When it is off, enable it on kube-apiserver in every version and, from 1.36, also on kube-controller-manager. It is not confirmed for the clusters of the maintainers: ask the administrator of the cluster whether it is switched on
  - from Kubernetes 1.36 the autoscaler raises a consumer from 0 replicas only when it scaled the consumer to 0 itself, a consumer that is at 0 replicas for another reason (scaled by hand) is not raised, and `kubectl describe hpa` shows `ScalingActive` as `False` with the reason `ScalingDisabled`
- **Permissions of the deployment account** on `horizontalpodautoscalers` in the namespace of the project: `get`, `list`, `create`, `patch` and `delete`

To check it:

```bash
kubectl get --raw "/apis/external.metrics.k8s.io/v1beta1/namespaces/<namespace>/rabbitmq_queue_backlog"
kubectl auth can-i list horizontalpodautoscalers.autoscaling --namespace=<namespace>
kubectl auth can-i delete horizontalpodautoscalers.autoscaling --namespace=<namespace>
```

Example configuration:

[prometheus-adapter](https://github.com/kubernetes-sigs/prometheus-adapter) can serve the metric from the per-queue metrics of the [`rabbitmq_prometheus` plugin](https://www.rabbitmq.com/docs/prometheus) (`rabbitmq_detailed_queue_messages_ready` from `/metrics/detailed?family=queue_coarse_metrics` on the port 15692, exposing the port is all the package does), scraped by Prometheus with the `namespace` label.
The rule goes into the values of the prometheus-adapter Helm chart (in the configuration file of the adapter itself the list is named `externalRules`):

```yaml
rules:
    external:
        -   seriesQuery: rabbitmq_detailed_queue_messages_ready{namespace!="",queue!=""}
            name:
                matches: ^rabbitmq_detailed_queue_messages_ready$
                as: rabbitmq_queue_backlog
            resources:
                overrides:
                    namespace:
                        resource: namespace
            metricsQuery: max by (queue) (<<.Series>>{<<.LabelMatchers>>})
```

</details>

## Related pages

- [Declare consumers](consumers.md): the consumers and the keys of the `autoscaling` block
- [Configure the components](components.md): RabbitMQ, the source of the metric
- [Customize the manifests](customizing-manifests.md): overriding the autoscaler template
- [Autoscale PHP-FPM and the Storefront](autoscaling.md): the autoscalers by CPU
