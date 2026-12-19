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

<!--
Where: file names in backticks (`deploy-project.sh`, `deploy/consumers.yaml`), CI/CD variable as plain text, as in the
Set in column. Default: a short phrase saying what happens without any setup (Off, The cron pod runs no job).
Cluster row with requirements: "<short list>, see Cluster requirements below".
Since: an optional last row `| **Since** | 5.9.0 |`, only for a feature added after the documentation was introduced
(the version of the open section of UPGRADE.md). A variable, key or check added later to an existing feature ends its
description with "Since 5.9.0." instead.
A guide with nothing to set in the project (a cluster side feature): You set is "Nothing in the project", Where names
what is configured (e.g. Nodes of the cluster), and ## Setup and ## Options are left out.
-->

## Setup

<!--
The smallest working setup. One action: one lead-in line and one block. More actions: numbered steps, one action each,
the block indented by 3 spaces under its step. Context lines place the change: a declaration right after DOMAINS,
a source line between the parts before and after it.
A guide with several tasks has one lead-in sentence here that names the tasks ("Each task below changes ..."), then
each task under its own ### heading named in the imperative, with the same shape (a heading never follows a heading).
A table may stand inside a numbered step, indented by 3 spaces like a code block.
In YAML, a list item that is a mapping is written "-   key:", a scalar "- value". Inside merge() a diff shows the
function line and "..." as context.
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
the first sentence of the description, sorted alphabetically by name, case-insensitive. Keys of a YAML file or entries
of an array get their own table | Key | Default | Description |, described in full here only. When another guide
already created the file, link to its table instead.
-->

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `<VARIABLE>` | Not set | `deploy-project.sh` | <First sentence of the description in the reference.> |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

<!--
What the deployment does with the feature, its checks and what it deletes or leaves behind.
Check rows are copied from docs/reference/deployment-checks.md: identical rows, only those of the group of this guide,
in the order of that group.
-->

<One or two sentences on what the deployment does with the setup.>

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| <What is checked> | Validation | Stops the deployment | `<message up to the end of its first sentence>` |

<!-- A log example is optional: only when an expected file of a scenario shows the situation. Lines produced by the
test simulation itself (starting with === or containing simulated) are left out with "...". -->

The log of a deployment with <the situation>:

<!-- tests/scenarios/<scenario>/expected/output.log -->
```text
<lines copied from the expected file, unchanged>
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

<!--
Only when the group of this guide in docs/reference/leftover-resources.md has rows: the same rows, then the line below.
With no rows there is no table.
-->

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `<kind>/<name>` | <when it stays> | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<!--
Collapsed blocks come here, Cluster requirements first, then the edge cases. Leave them out when they do not apply.
First sentence: "Clusters operated by the maintainers of this package meet these requirements." only when the
maintainers confirmed it for this feature, otherwise "Ask the administrator of the cluster whether it meets these requirements."
Permissions of the deployment account belong to the block of the guide whose setup makes the deployment need them.
"To check it:" and "Example configuration:" are left out when there is no verified command or example.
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
