[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Declare consumers

Consumers are Symfony Messenger workers (`messenger:consume`) deployed as `consumer-<name>` deployments.
A project declares them in the `DEFAULT_CONSUMERS` array, in `deploy/consumers.yaml`, or in both.

| At a glance | |
| --- | --- |
| **You set** | `DEFAULT_CONSUMERS`, or `deploy/consumers.yaml` and the `source` of `deploy/parts/consumers.sh` |
| **Where** | `deploy-project.sh`, `deploy/consumers.yaml` |
| **Default** | No consumers |
| **Cluster** | Permissions of the deployment account with `deploy/consumers.yaml`, see Cluster requirements below |

## Setup

Declare consumers in `DEFAULT_CONSUMERS` or in `deploy/consumers.yaml`, the file also declares the autoscaling of a consumer, which the array cannot.

### Declare consumers in DEFAULT_CONSUMERS

Declare each consumer in the `merge()` function of `deploy-project.sh` as `<name>:<transports separated by spaces>:<replicas>`:

```diff
  function merge() {
+     DEFAULT_CONSUMERS=(
+         "product-recalculation:product_recalculation_priority_high product_recalculation_priority_regular:1"
+     )
+
      ...
```

### Declare consumers in consumers.yaml

1. Source the part in the `deploy()` function of `deploy-project.sh` before `environment-variables.sh`, which injects the environment variables into the generated deployments:

   ```diff
         source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
   +     source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
         source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
   ```

2. Create `deploy/consumers.yaml` in the application root:

   ```yaml
   # deploy/consumers.yaml
   consumers:
       -   name: product-recalculation
           transports: [product_recalculation_priority_high, product_recalculation_priority_regular]
           replicas: 1
       -   name: email
           transports: [email_transport]
           replicas: 1
   ```

3. Remove the moved consumers from `DEFAULT_CONSUMERS`, and the whole array when all consumers are moved.

Write the numbers in decimal.
Quote the transport and queue names that YAML would read as something other than a string (`"123"`, `"true"`).
To scale a consumer by the backlog of its queues, add the `autoscaling` block, see [Autoscale consumers by queue backlog](consumer-autoscaling.md).

> [!NOTE]
> Consumer names have to be unique across `deploy/consumers.yaml`, `DEFAULT_CONSUMERS` and the hand-written `consumer-<name>.yaml` deployments in `orchestration/kubernetes/deployments`.
> Consumers with different names are deployed side by side.

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DEFAULT_CONSUMERS` | Not set | `deploy-project.sh` | The consumers declared in the `merge()` function, each as `<name>:<transports separated by spaces>:<replicas>`. |

All variables are listed in [Variables](../reference/variables.md).

The keys of a consumer in `deploy/consumers.yaml`:

| Key | Default | Description |
| --- | --- | --- |
| `name` | Required | The name of the deployment `consumer-<name>`: lowercase letters, digits and dashes, starting and ending with a letter or digit, at most 54 characters. |
| `transports` | Required | The non-empty list of Symfony Messenger transport names passed to `messenger:consume`, with the same character rules as `autoscaling.queues`. |
| `replicas` | Required | The static replica count (an integer, `0` allowed), required even with an `autoscaling` block. It is used when the consumer is not autoscaled. |
| `autoscaling` | Not set | The block that scales the consumer by the backlog of its queues, omit it for a consumer that always runs with `replicas`. |
| `autoscaling.minReplicas` | Required | The lower bound of the autoscaler. `0` scales the consumer to zero pods while its queues are empty, see [Autoscale consumers by queue backlog](consumer-autoscaling.md#scale-a-consumer-to-zero). |
| `autoscaling.maxReplicas` | Required | The upper bound of the autoscaler, greater than `minReplicas`. |
| `autoscaling.threshold` | Required | The target count of ready messages per pod, a positive integer, see [Autoscale consumers by queue backlog](consumer-autoscaling.md#autoscale-a-consumer). |
| `autoscaling.queues` | `transports` | The non-empty list of RabbitMQ queue names the autoscaler watches. Set it when a queue name differs from its transport name (see `config/packages/messenger.yaml`), the names consist of letters, digits, `_`, `.` and `-`, start and end with a letter or digit and have at most 63 characters. |

## What happens during the deployment

The part reads `deploy/consumers.yaml` of the checkout of the deploy job while it prepares the manifests and generates one `consumer-<name>` `Deployment` for every consumer.
The file is read during the deployment, so changing the replicas or the thresholds needs no rebuild of the image of the application. `DEFAULT_CONSUMERS` is read by the merge in the build of the image, so changing it needs a new image.
The whole file, including the `autoscaling` blocks, is validated on every deployment, also when `ENABLE_CONSUMER_AUTOSCALING` is not set, so a mistake stops the deployment on every environment.
Unknown keys of a consumer and of its `autoscaling` block are refused too, so a misspelled key is not silently ignored.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A consumer has an invalid name | Preparation | Stops | `Consumer name must match ^[a-z0-9]([a-z0-9-]{0,52}[a-z0-9])?$ (lowercase, starting and ending with a letter or digit, at most 54 characters), got '<name>'` |
| A consumer has an unknown key | Preparation | Stops | `Consumer '<name>': unknown key '<key>', allowed are name, transports, replicas and autoscaling` |
| A consumer has an unknown key in `autoscaling` | Preparation | Stops | `Consumer '<name>': unknown key 'autoscaling.<key>', allowed are minReplicas, maxReplicas, threshold and queues` |
| A consumer name is declared more than once | Preparation | Stops | `Consumer names must be unique across deploy/consumers.yaml, DEFAULT_CONSUMERS and orchestration/kubernetes/deployments, declared more than once:` |
| A transport or queue name is invalid | Preparation | Stops | `Consumer '<name>': transport or queue name must be a string (quote a number or a boolean) matching ^[A-Za-z0-9]([A-Za-z0-9_.-]{0,61}[A-Za-z0-9])?$, got '<value>'` |
| `autoscaling` is not a map | Preparation | Stops | `Consumer '<name>': autoscaling must be a map with minReplicas, maxReplicas, threshold and optional queues, got '<value>'` |
| `autoscaling.maxReplicas` is not an integer | Preparation | Stops | `Consumer '<name>': autoscaling.maxReplicas must be an integer greater than autoscaling.minReplicas, got '<value>'` |
| `autoscaling.maxReplicas` is not greater than `autoscaling.minReplicas` | Preparation | Stops | `Consumer '<name>': autoscaling.maxReplicas (<value>) must be greater than autoscaling.minReplicas (<value>)` |
| `autoscaling.minReplicas` is not a non-negative integer | Preparation | Stops | `Consumer '<name>': autoscaling.minReplicas must be a non-negative integer (0 needs the HPAScaleToZero feature gate on the cluster), got '<value>'` |
| `autoscaling.queues` is not a non-empty list | Preparation | Stops | `Consumer '<name>': autoscaling.queues must be a non-empty list (or omitted to use transports)` |
| `autoscaling.threshold` is not a positive integer | Preparation | Stops | `Consumer '<name>': autoscaling.threshold must be a positive integer of ready messages per pod, got '<value>'` |
| `deploy/consumers.yaml` cannot be read | Preparation | Stops | `deploy/consumers.yaml cannot be read:` |
| `deploy/consumers.yaml` cannot be validated | Preparation | Stops | `deploy/consumers.yaml cannot be validated` |
| `deploy/consumers.yaml` does not declare a non-empty list of consumers | Preparation | Stops | `deploy/consumers.yaml must declare a non-empty list of consumers (each with name, transports, replicas) under the consumers key` |
| `deploy/consumers.yaml` does not exist | Preparation | Skips the consumers | `Prepare Consumers` |
| `deploy/parts/consumers.sh` is sourced after `deploy/parts/environment-variables.sh` | Preparation | Stops | `consumers.sh must be sourced before environment-variables.sh in deploy-project.sh` |
| `replicas` is not a non-negative integer | Preparation | Stops | `Consumer '<name>': replicas must be a non-negative integer, got '<value>'` |
| `transports` is not a non-empty list | Preparation | Stops | `Consumer '<name>': transports must be a non-empty list` |
| `deploy/consumers.yaml` exists, but `deploy/parts/consumers.sh` is not sourced | Validation | Stops | `deploy/consumers.yaml exists, but deploy/parts/consumers.sh was not sourced, so its consumers would not be deployed.` |

The log of a deployment that declares the consumer `email` twice in `deploy/consumers.yaml`:

<!-- tests/scenarios/consumers-duplicate-name/expected/output.log -->
```text
Prepare Domains [OK]
Prepare RabbitMQ management domain [OK]
Prepare Consumers [ERROR] Consumer names must be unique across deploy/consumers.yaml, DEFAULT_CONSUMERS and orchestration/kubernetes/deployments, declared more than once:
email
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

`kubectl apply` does not prune the `Deployment` of a renamed or removed consumer, delete `consumer-<old-name>` yourself, for `DEFAULT_CONSUMERS` as well:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `deployment.apps/consumer-<name>` | the consumer is renamed or removed, in `DEFAULT_CONSUMERS` as in `deploy/consumers.yaml` | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<details>
<summary>Cluster requirements</summary>

Ask the administrator of the cluster whether it meets these requirements.

The cluster needs:

- **Permissions of the deployment account** on `horizontalpodautoscalers` in the namespace of the project: `list` and `delete`, needed by every deployment of a project with `deploy/consumers.yaml`, also without autoscaling

To check it:

```bash
kubectl auth can-i list horizontalpodautoscalers.autoscaling --namespace=<namespace>
kubectl auth can-i delete horizontalpodautoscalers.autoscaling --namespace=<namespace>
```

</details>

## Related pages

- [Autoscale consumers by queue backlog](consumer-autoscaling.md): the `autoscaling` block of a consumer
- [Pass environment variables to the containers](environment-variables.md): the variables the consumers get
- [Configure the components](components.md): consumers while RabbitMQ is switched off
- [Run background jobs on selected nodes](node-placement.md): where the consumers run
