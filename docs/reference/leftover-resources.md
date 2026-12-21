[Documentation](../../README.md#documentation) / [Reference](../../README.md#reference)

# Resources that are no longer deployed

This page lists the resources that stay in the namespace when the deployment stops applying them, and what the deployment does with each of them.
The resources are grouped by the page that explains them, in the order of the documentation.

`kubectl apply` never deletes anything, so a resource that an earlier deployment applied stays in the namespace when this deployment does not apply it.
The deployment deletes only the autoscalers of consumers and the TTFB probes it created, because an autoscaler left behind keeps scaling its consumer and a probe left behind keeps measuring its page.
The resources of a switched off component, the autoscalers of PHP-FPM and the Storefront left by `ENABLE_AUTOSCALING` and the RabbitMQ management `Ingress` are reported at the end of a deployment that gets there, with the command deleting them, and the deployment never deletes them.
Every other resource stays without a word.

The report of a production deployment with RabbitMQ and Gotenberg switched off:

<!-- tests/scenarios/without-rabbitmq-and-gotenberg/expected/output.log -->
```text
[WARNING] The namespace still contains resources of earlier deployments that this deployment does not deploy:
    statefulset.apps/rabbitmq
    service/rabbitmq
    ingress.networking.k8s.io/rabbitmq-domain
    persistentvolumeclaim/rabbitmq-data-rabbitmq-0
    deployment.apps/gotenberg
    service/gotenberg
They are not deleted automatically. Delete them once they are not needed:
    kubectl delete --namespace=myproject-production statefulset.apps/rabbitmq service/rabbitmq ingress.networking.k8s.io/rabbitmq-domain persistentvolumeclaim/rabbitmq-data-rabbitmq-0 deployment.apps/gotenberg service/gotenberg
The persistent volume claim holds the data of RabbitMQ, including the messages that were not consumed yet.
See https://github.com/shopsys/deployment/blob/HEAD/docs/reference/leftover-resources.md
```

## Add and remove domains

See [Add and remove domains](../guides/domains.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `ingress.networking.k8s.io/eshop-domain-<index>` | `DOMAINS` lists fewer domains than before, the ingresses are numbered from `0` in the order of `DOMAINS` | Nothing |

## Restrict access to the domains

See [Restrict access to the domains](../guides/access.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `ingress.networking.k8s.io/eshop-mcp` | `MCP_INGRESS_ENABLED` is set to a value other than `1` | Nothing |
| `secret/http-auth` | `RUNNING_PRODUCTION=1` and `FORCE_HTTP_AUTH_IN_PRODUCTION` lists no domain | Nothing |

## Configure the components

See [Configure the components](../guides/components.md).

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

## Declare consumers

See [Declare consumers](../guides/consumers.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `deployment.apps/consumer-<name>` | the consumer is renamed or removed, in `DEFAULT_CONSUMERS` as in `deploy/consumers.yaml` | Nothing |

## Autoscale consumers by queue backlog

See [Autoscale consumers by queue backlog](../guides/consumer-autoscaling.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `horizontalpodautoscaler.autoscaling/consumer-<name>` | `deploy/consumers.yaml` exists and the consumer loses its `autoscaling` block, is renamed or removed, or `ENABLE_CONSUMER_AUTOSCALING` is `false` | Deletes it |
| `horizontalpodautoscaler.autoscaling/consumer-<name>` | `deploy/consumers.yaml` is removed | Nothing |

## Autoscale PHP-FPM and the Storefront

See [Autoscale PHP-FPM and the Storefront](../guides/autoscaling.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `horizontalpodautoscaler.autoscaling/storefront` | `ENABLE_AUTOSCALING` is not `true` while the Storefront is switched on | Reports it |
| `horizontalpodautoscaler.autoscaling/webserver-php-fpm` | `ENABLE_AUTOSCALING` is not `true` | Reports it |

## Customize the manifests

See [Customize the manifests](../guides/customizing-manifests.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `<resource>/<name>` of a manifest of the project | the manifest is removed from `orchestration/kubernetes/` or from its kustomization | Nothing |

## Monitor the time to first byte

See [Monitor the time to first byte](../guides/ttfb-monitoring.md).

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `probe.monitoring.coreos.com/<name>` | a probe created by other means is not configured in `TTFB_PROBES` | Nothing |
| `probe.monitoring.coreos.com/ttfb-<lowercased-type>` | its type is removed from `TTFB_PROBES`, or `TTFB_PROBES` is emptied or removed, in the environment `prod` | Deletes it |
| `probe.monitoring.coreos.com/ttfb-<lowercased-type>` | its type is removed while another configured probe is skipped with a warning, `TTFB_PROBES_ENABLED=0` is set or `deploy/parts/probes.sh` is not sourced | Nothing |

## Related pages

- [Deployment checks](deployment-checks.md): the report among the other checks
- [Configure the components](../guides/components.md): switching off the components the report is about
- [Variables](variables.md): the variables that change what is deployed
