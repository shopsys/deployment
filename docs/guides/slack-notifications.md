[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Notify Slack about deployments

The deployment posts a message to a Slack channel when it starts and when it ends, with the list of changes that are being deployed.
A project wants it to let the team follow the deployments of production without opening the pipeline.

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
The job image needs `python` and `pip`: with `SLACK_CHANNEL` set, `deploy/functions.sh` runs `pip install requests` when it is sourced, and the messages are posted by `python deploy/slack-notification.py`.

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

When the deployment stops after the parts prepared the manifests, it posts the error message with links to the website (`DOMAIN_HOSTNAME_1`) and to the pipeline and mentions `@here`.
This covers a failed validation, which posts the error message without a start message before it, a failed check of the cluster, a failed migration or rollout and a failed check of a website.
A stop while the parts prepare the manifests, and a missing required variable, post nothing.
At the end of a successful deployment it posts the success message:

![Notify about end of deployment](../images/slack-deploy-end.png)

> [!WARNING]
> A message that Slack refuses and a lookup of the changes that the GitLab API answers with an error or with no earlier deployment stop the deployment with a Python traceback, there is no message of the deployment. The first deployment of the environment `production` has no earlier deployment, set `SLACK_DISABLE_CHANGES` for it. The start message is posted before the namespace is created, the end message after everything is deployed, so a stop of the end message fails the job of a deployed version.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A request to Slack or to the GitLab API times out | Cluster check | Stops | `Traceback (most recent call last):` |
| Slack refuses the start message | Cluster check | Stops | `Error: <error of Slack>` |
| `SLACK_CHANNEL` is set, but `SLACK_TOKEN` is not | Cluster check | Warns, posts nothing | `Error: Missing env variables SLACK_TOKEN or SLACK_CHANNEL` |
| The GitLab API answers with an error, for example because `API_TOKEN` is missing or invalid | Cluster check | Stops | `KeyError: 0` |
| The GitLab API returns no successful deployment of the environment `production` | Cluster check | Stops | `IndexError: list index out of range` |
| A request to Slack times out | End | Stops | `Traceback (most recent call last):` |
| Slack refuses the end message | End | Stops | `Error: <error of Slack>` |

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

## Related pages

- [Installation](../getting-started/installation.md): the CI/CD variables of a project
- [Overview](../getting-started/overview.md): the stages of a deployment
- [Variables](../reference/variables.md): all variables in one place
