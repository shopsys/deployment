[Documentation](../../README.md#documentation) / [Reference](../../README.md#reference)

# <Title: Variables, Deployment checks or Resources that are no longer deployed>

<!--
Copy to docs/reference/<page>.md and delete every comment.
Intro: one or two sentences saying what the page lists and that it is grouped by the page that explains the entries.

Groups: one ## per page that explains the entries, named exactly as that page's title, in the order of the index in
README.md. Each group starts with "See [<Title>](<link>)." and has one table. Rows are sorted alphabetically by their
first cell. The table of each page:

variables.md              | Variable | Default | Set in | Description |
                          Default: the value in backticks, Required or Not set.
                          Set in: CI/CD variable, `deploy-project.sh` or Either. Arrays are `deploy-project.sh`.
                          Description: at most two sentences, its first sentence is what the guides repeat.
deployment-checks.md      | Check | Stage | Result | Message in the log |
                          Starts with ## Stages (see below) before the groups.
                          Result starts with Stops, Warns or Skips.
                          Message: as printed, without [ERROR] or [WARNING], up to the first full stop,
                          variable parts as <placeholders>.
leftover-resources.md     | Resource | Left behind when | What the deployment does |
                          Resource: as "kubectl get -o name" prints it, e.g. `service/storefront`.
                          What the deployment does: Reports it, Deletes it or Nothing.
                          Starts with one short paragraph and the log of the report, copied from an expected file.
-->
<What the page lists, in one sentence.>
<How it is grouped, in one sentence.>

<!-- deployment-checks.md only: -->
## Stages

| Stage | When | A stop leaves |
| --- | --- | --- |
| Preparation | while the parts prepare the manifests (the `Prepare ...` lines) | nothing deployed |
| Validation | after the parts, before anything is deployed | nothing deployed |
| Cluster check | dry runs after the namespace and its secrets are prepared, before the crons are locked | the namespace and its secrets prepared, nothing of the application changed |
| Deployment | the crons are locked, the application is migrated, the new version is applied and waited for | <what the failed step leaves, verified in deploy/parts/deploy.sh for each row> |
| End | after the maintenance page is turned off: the check of the websites, the report of leftover resources | the new version deployed |

## <Title of the page that explains these entries>

See [<Title of the page>](../guides/<page>.md).

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `<VARIABLE>` | Not set | Either | <First sentence, repeated by the guide.> <Second sentence, only here.> |

## Related pages

- [<Title of the page>](<page>.md): <why, a few words>
