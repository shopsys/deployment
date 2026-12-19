[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Run background jobs on selected nodes

The cron and consumer pods tolerate the taint `workload=background:NoSchedule` and prefer the nodes labelled `workload=background`.
A cluster that keeps the background jobs on their own nodes, away from the pods that serve the visitors, labels and taints those nodes, the project sets nothing.

| At a glance | |
| --- | --- |
| **You set** | Nothing in the project, the label and the taint of the nodes |
| **Where** | Nodes of the cluster |
| **Default** | The cron and consumer pods run on any node, nodes labelled `workload=background` are preferred |
| **Cluster** | A label and a taint on the nodes, see Cluster requirements below |

## What happens during the deployment

The deployment applies the pod templates of the package as they are, the placement is decided by the scheduler of the cluster:

| Pods | Toleration of `workload=background:NoSchedule` | Node affinity |
| --- | --- | --- |
| Cron | Yes | Prefers the nodes labelled `workload=background` |
| Consumers, also those declared in `deploy/consumers.yaml` | Yes | Prefers the nodes labelled `workload=background` |
| PHP-FPM, Storefront, Redis, RabbitMQ, Gotenberg, the migration job | No | None |

- A node with the taint accepts only the pods that tolerate it, so the pods without the toleration run on the other nodes.
- The cron and consumer pods only prefer the labelled nodes, they run on other nodes when the labelled nodes have no room. The taint alone does not keep them there.
- RabbitMQ has no toleration, so it never runs on a node with the taint.

<details>
<summary>Cluster requirements</summary>

Ask the administrator of the cluster whether it meets these requirements.

The cluster needs:

- **Nodes labelled `workload=background`** for the background pods to prefer.
- **The taint `workload=background:NoSchedule`** on the same nodes, to keep the other pods away. See [taints and tolerations](https://kubernetes.io/docs/concepts/scheduling-eviction/taint-and-toleration/) in the Kubernetes documentation.

To check it:

```bash
kubectl get nodes --selector=workload=background
kubectl get nodes --output=custom-columns=NAME:.metadata.name,TAINTS:.spec.taints
```

Example configuration:

```bash
kubectl label nodes <node-name> workload=background
kubectl taint nodes <node-name> workload=background:NoSchedule
```

</details>

## Related pages

- [Add cron instances](cron.md): the cron pods that prefer the nodes
- [Declare consumers](consumers.md): the consumer pods that prefer the nodes
- [Customize the manifests](customizing-manifests.md): change the placement of a pod by a patch
