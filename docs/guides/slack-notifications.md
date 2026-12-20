[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Notify Slack about deployments

The deployment posts a message to a Slack channel when it starts, when it ends, when it stops and when a check of the configuration stops it, with the list of changes that are being deployed.
A project wants it to let the team follow the deployments of production without opening the pipeline.
A failed notification never stops the deployment.

| At a glance | |
| --- | --- |
| **You set** | `SLACK_TOKEN`, `SLACK_CHANNEL`, `API_TOKEN`, `JIRA_URL`, `SLACK_DISABLE_CHANGES` |
| **Where** | CI/CD variable |
| **Default** | Off, nothing is posted without `SLACK_CHANNEL` |
| **Cluster** | Nothing extra |

## Setup

The notifications work with GitLab and Slack only: the list of changes is built from the deployments of the GitLab project.

1. Create a Slack app with the bot token scopes `chat:write` and `chat:write.public`, install it to the workspace and copy its Bot User OAuth Token.
2. Create a GitLab token that can read the deployments of the project.
3. Create these CI/CD variables, set `SLACK_CHANNEL` for the production environment only:

   | CI/CD variable | Value |
   | --- | --- |
   | `SLACK_TOKEN` | the Bot User OAuth Token of the Slack app |
   | `SLACK_CHANNEL` | the ID of the channel to post to |
   | `API_TOKEN` | the GitLab token of step 2 |

4. Optionally create `JIRA_URL`, so the issue IDs in the commit messages become links.
   The ID is appended to the value directly, so the value has to end with the path before the ID, for example `https://jira.example.com/browse/`.

5. Run the deployment.

GitLab sets `CI_API_V4_URL`, `CI_PROJECT_ID`, `CI_JOB_URL` and `CI_COMMIT_SHA` in every job, you do not create them.
The job image needs `python` and `pip` for the notifications: with `SLACK_CHANNEL` set, `deploy/functions.sh` runs `pip install requests` when it is sourced, and the messages are posted by `python deploy/slack-notification.py`.
Without them the notifications are skipped with a warning and the deployment goes on.

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `API_TOKEN` | Not set | CI/CD variable | A GitLab token that can read the deployments of the project, used to find the commit of the last successful deployment of the environment `production`. |
| `CI_API_V4_URL` | Not set | Predefined by GitLab | The URL of the GitLab API, asked for the commit of the last successful deployment of the environment `production`. |
| `CI_COMMIT_SHA` | Not set | Predefined by GitLab | The deployed commit, where the list of changes ends. |
| `CI_JOB_URL` | Not set | Predefined by GitLab | The job the messages link to. |
| `CI_PROJECT_ID` | Not set | Predefined by GitLab | The GitLab project whose deployments are read. |
| `JIRA_URL` | Not set | CI/CD variable | The prefix of the links of Jira issues: an issue ID in brackets (`[ABC-123]`) in a commit message becomes a link to `JIRA_URL` followed by the ID. |
| `SLACK_CHANNEL` | Not set | CI/CD variable | The channel the deployment posts its messages to, nothing is posted without it. |
| `SLACK_DISABLE_CHANGES` | Not set | CI/CD variable | Any value, also `false`, leaves out the message with the changes. |
| `SLACK_TOKEN` | Not set | CI/CD variable | The token of the Slack app the messages are posted with. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

When the validation of the configuration passes, the deployment posts a message that the deployment started, with a link to the pipeline (`CI_JOB_URL`, `https://example.com` when it is not set), before it creates the namespace.
The list of changes follows as a reply in its thread:

![Notify about starting of deployment with preview of features](../images/slack-deploy-start.png)

- The changes are the subjects of the commits (first parent only) between the last successful deployment of the GitLab environment `production` and `CI_COMMIT_SHA`.
- A commit whose subject contains `!ignore` is left out.
- An issue ID in brackets, for example `[ABC-123]`, becomes a link when `JIRA_URL` is set.
- The start message always says that the deployment to production started, so set `SLACK_CHANNEL` for the production environment only.
- The lookup of the changes runs only without `SLACK_DISABLE_CHANGES`.

When the deployment stops, it posts one of two messages, depending on whether a check of the configuration stopped it before it changed anything on the cluster.

- **Configuration error**: a check of the configuration stopped the deployment before the namespace was created, nothing was changed on the cluster. The message holds the reason and the link to the pipeline and does not mention `@here`. It is posted instead of the error message, without a start message before it.
- **Error**: the deployment stopped after the namespace exists. The message holds the links to the website (`DOMAIN_HOSTNAME_1`) and to the pipeline and mentions `@here`.

The configuration error message is posted by the stops of the checks of the package: the validation of the configuration, the checks of the parts sourced before `deploy/parts/deploy.sh` (consumers, domains, Kubernetes variables, TTFB probes, switches of the components, extra containers, patches and resources of the project) and a missing required variable.
A project that stops its own `deploy-project.sh` on a mistake of the configuration can call `configuration_error "<message>"` from `deploy/functions.sh`, which prints the message, posts the configuration error and exits with 1.
The reason is the first line of the message of the package without the `[ERROR]` mark, cut at 300 characters.
When the validation finds several errors, it is `<n> errors, the first: <the first line of the first error>`.
The output of `kustomize` or `yq` is never posted, it stays in the log of the job.

The error message is posted by the stops of the checks of the consumer autoscalers and of the TTFB probes against the cluster, a failed migration or rollout, a failed check of a website and any failed command of the deployment.
A stop by a command that prints no message of the package while the parts prepare the manifests posts nothing, and neither does a stop in the merge.
At the end of a successful deployment it posts the success message:

![Notify about end of deployment](../images/slack-deploy-end.png)

> [!NOTE]
> A message that Slack refuses, a request that fails and a lookup of the changes that the GitLab API does not answer with a deployment of the environment `production` never stop the deployment: the line of the error is printed, and the list of changes is left out of the Slack message. This also holds for the first deployment of the environment `production`, which has no earlier deployment.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| `pip install requests` fails | Preparation | Warns | `pip install requests for the Slack notifications failed, the result of the deployment is not affected` |
| `pip` is not available | Preparation | Warns | `pip is not available, requests for the Slack notifications was not installed` |
| A request to Slack fails | Cluster check | Warns | `Error: the request to Slack failed (<ExceptionType>)` |
| `python` is not available | Cluster check | Warns | `python is not available, the Slack notification was not sent` |
| Slack answers without JSON | Cluster check | Warns | `Error: Slack answered with the HTTP status <code> and not with JSON` |
| Slack refuses the start message | Cluster check | Warns | `Error: <error of Slack>` |
| `SLACK_CHANNEL` is set, but `SLACK_TOKEN` is not | Cluster check | Warns, posts nothing | `Error: Missing env variables SLACK_TOKEN or SLACK_CHANNEL` |
| The GitLab API does not tell the commit of the last deployment of the environment `production` | Cluster check | Skips the list of changes | `The list of changes is left out of the Slack message: <reason>` |
| The notification fails, for example `python` cannot run the script | Cluster check | Warns | `Slack notification failed, the result of the deployment is not affected` |
| The Python module `requests` is not installed | Cluster check | Warns, posts nothing | `Error: The Python module requests is not installed (pip install requests)` |
| The script of the notification raises an exception | Cluster check | Warns | `Error: The Slack notification failed: <ExceptionType>: <message>` |
| A request to Slack fails | End | Warns | `Error: the request to Slack failed (<ExceptionType>)` |
| `python` is not available | End | Warns | `python is not available, the Slack notification was not sent` |
| Slack refuses the end message | End | Warns | `Error: <error of Slack>` |
| The notification fails, for example `python` cannot run the script | End | Warns | `Slack notification failed, the result of the deployment is not affected` |

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

## Related pages

- [Installation](../getting-started/installation.md): the CI/CD variables of a project
- [Overview](../getting-started/overview.md): the stages of a deployment
- [Variables](../reference/variables.md): all variables in one place
