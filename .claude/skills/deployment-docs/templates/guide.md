[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# <Title: what the reader achieves, imperative, sentence case>

<!--
Copy to docs/guides/<feature>.md and delete every comment.
Intro: one to three sentences. What the feature does and when a project wants it. No history, no "this page".
-->
<What the feature does, in one sentence.>
<When a project wants it, in one sentence.>

| At a glance | |
| --- | --- |
| **You set** | `<VARIABLE>`, the `source` of `deploy/parts/<part>.sh` |
| **Where** | `deploy-project.sh` |
| **Default** | Off |
| **Cluster** | Nothing extra |

<!-- Cluster row with requirements: "<short list>, see Cluster requirements below". -->

## Setup

<!--
The smallest working setup. One action: one lead-in line and one block. More actions: numbered steps, one action each,
the block indented by 3 spaces under its step. Context lines place the change: a declaration right after DOMAINS,
a source line between the parts before and after it.
A guide with several tasks puts each task here under its own ### heading named in the imperative, with the same shape.
-->

1. Declare `<VARIABLE>` in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`:

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
         )

   +     <VARIABLE>=<value>
   +
         ...
   ```

2. Source the part right before `deploy.sh`:

   ```diff
         source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"
   +     source "${DEPLOY_TARGET_PATH}/parts/<part>.sh"
         source "${DEPLOY_TARGET_PATH}/parts/deploy.sh"
     }
   ```

## Options

<!--
Rows of the variables of this feature, copied from docs/reference/variables.md with the same first three cells and only
the first sentence of the description. Keys of a YAML file or entries of an array get their own table
| Key | Default | Description |, described in full here only.
-->

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `<VARIABLE>` | Not set | `deploy-project.sh` | <First sentence of the description in the reference.> |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

<!--
What the deployment does with the feature, its checks and what it deletes or leaves behind.
Check rows are copied from docs/reference/deployment-checks.md (same first cells, first sentence of the message).
-->

<One or two sentences on what the deployment does with the setup.>

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| <What is checked> | Validation | Stops the deployment | `<message up to its first full stop>` |

The log of a deployment with <the situation>:

<!-- tests/scenarios/<scenario>/expected/output.log -->
```text
<lines copied from the expected file, unchanged>
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

<!--
Collapsed blocks come here, Cluster requirements first, then the edge cases. Leave them out when they do not apply.
First sentence: "Clusters operated by the maintainers of this package meet these requirements." only when the
maintainers confirmed it for this feature, otherwise "Ask the administrator of the cluster whether it meets these requirements."
-->

<details>
<summary>Cluster requirements</summary>

Ask the administrator of the cluster whether it meets these requirements.

The cluster needs:

- **<Requirement>** <version or setting, verified>

To check it:

```bash
kubectl get <resource> --namespace=<namespace>
```

Example configuration:

```yaml
<smallest cluster side configuration>
```

</details>

<details>
<summary><Edge case task in the imperative></summary>

<Short intro: when this applies.>

1. <Step>
2. <Step>

</details>

## Related pages

- [<Title of the page>](<page>.md): <why, a few words>
