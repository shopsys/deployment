from enum import Enum
import os
import subprocess
import re
import sys
from typing import List, Optional

# A missing module is reported by the main block, the deployment goes on without the notification
try:
    import requests
except ImportError:
    requests = None


# The deployment never stops because of a notification (see docs/guides/slack-notifications.md): every failure is printed
# as one line and the script exits with 0. The requests carry SLACK_TOKEN and API_TOKEN in their headers, so only the error
# of Slack and the type of an exception of requests are printed, never the request itself.


class Type(Enum):
    SUCCESS = 0
    ERROR = 1


def get_deploy_changes(last_deployment_commit: str, current_deployment_commit: str) -> list:
    # get changes from git log
    # git log --first-parent master {last_deployment_commit}..{current_deployment_commit} --pretty=format:"%s"
    # and parse it

    try:
        # Run the git log command
        result = subprocess.run(
            ['git', 'log', '--first-parent', f"{last_deployment_commit}..{current_deployment_commit}",
             '--pretty=format:%s'],
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=True,
            text=True
        )
        # Split the output into individual changes
        changes = result.stdout.split('\n')
        formatted_changes = [f"• {parse_change(change)}\n" for change in changes if '!ignore' not in change]
        return formatted_changes
    except subprocess.CalledProcessError as e:
        print(f"Error: {e.stderr}")
        return []


def parse_change(change: str) -> str:
    jira_url = os.getenv('JIRA_URL', None)
    if jira_url is None:
        return change

    match = re.search(r'\[([a-zA-Z0-9]+-\d+)\]', change)
    if match:
        ticket_id = match.group(1)
        link = f"<{jira_url}{ticket_id}|[{ticket_id}]>"
        change = change.replace(f"[{ticket_id}]", link)
    return change


def changes_left_out(reason: str) -> None:
    print(f"The list of changes is left out of the Slack message: {reason}")
    return None


def get_deployed_commit_hash() -> Optional[str]:
    """The commit of the last successful deployment of the environment production, None (with a line saying why) when
    the GitLab API does not tell it."""
    api_v4_url = os.environ.get('CI_API_V4_URL')
    project_id = os.environ.get('CI_PROJECT_ID')

    if not api_v4_url or not project_id:
        return changes_left_out('CI_API_V4_URL or CI_PROJECT_ID is not set')

    api_url = f"{api_v4_url}/projects/{project_id}"
    api_token = os.environ.get('API_TOKEN')

    try:
        response = requests.get(f"{api_url}/deployments?environment=production&status=success&sort=desc",
                                headers={'PRIVATE-TOKEN': api_token}, timeout=10)
    except requests.RequestException as e:
        return changes_left_out(f"the request to the GitLab API failed ({type(e).__name__})")

    if not 200 <= response.status_code < 300:
        return changes_left_out(f"the GitLab API answered with the HTTP status {response.status_code}")

    try:
        deployments = response.json()
    except ValueError:
        return changes_left_out('the GitLab API did not answer with JSON')

    if not isinstance(deployments, list):
        return changes_left_out('the GitLab API did not answer with a list of deployments')

    if len(deployments) == 0 or not isinstance(deployments[0], dict) or not deployments[0].get('sha'):
        return changes_left_out('the GitLab API returned no successful deployment of the environment production')

    return deployments[0]['sha']


def start_deploy() -> None:
    text = f":in_progress: Deployment to production started.\n :gitlab: <{os.getenv('CI_JOB_URL', 'https://example.com')}|View deployment pipeline>"

    message_id = call_slack(text)

    if os.environ.get('SLACK_DISABLE_CHANGES', '').strip().lower() not in ('', '0', 'false', 'no'):
        return

    # The changes are a reply in the thread of the start message
    if message_id is None:
        changes_left_out('there is no start message to reply to')
        return

    deployed_commit_hash = get_deployed_commit_hash()

    if deployed_commit_hash is None:
        return

    text = 'There are deploying changes:\n' + ''.join(
        get_deploy_changes(deployed_commit_hash, os.environ.get('CI_COMMIT_SHA')))
    call_slack(text, message_id, unfurl_links=True)


def end_deploy(end_type: Type) -> None:
    if end_type == Type.ERROR:
        text = f":x: Deployment ended with error.\n <https://{os.getenv('DOMAIN_HOSTNAME_1', 'example.com')}|Check your page> and <{os.getenv('CI_JOB_URL', 'https://example.com')}|View deployment pipeline> <!here>"
        call_slack(text)

    else:
        text = ':white_check_mark: Deployment successfully completed'
        call_slack(text)


def stop_deploy(reason: str) -> None:
    """The deployment was stopped by a check of the configuration before it changed anything on the cluster."""
    reason = redact(reason) or 'not given'
    # Slack reads <, > and & as the start of a link, a mention or an entity
    reason = reason.replace('&', '&amp;').replace('<', '&lt;').replace('>', '&gt;')
    text = f":warning: Deployment stopped by a check of the configuration, nothing was changed on the cluster.\n Reason: {reason}\n :gitlab: <{os.getenv('CI_JOB_URL', 'https://example.com')}|View deployment pipeline>"
    call_slack(text)


def call_slack(text: str, message_id: str = None, unfurl_links: bool = False) -> Optional[str]:
    """Posts the message, returns its ts, None when it was not posted or Slack did not tell its ts."""
    url = 'https://slack.com/api/chat.postMessage'

    data = {
        'channel': os.environ.get('SLACK_CHANNEL'),
        'text': text,
        'unfurl_links': bool(unfurl_links),
        'unfurl_media': bool(unfurl_links),
    }

    if message_id:
        data['thread_ts'] = message_id

    try:
        r = requests.post(url, json=data, headers={'content-type': 'application/json; charset=utf-8',
                                                   'Authorization': f"Bearer {os.environ.get('SLACK_TOKEN')}"}, timeout=10)
    except requests.RequestException as e:
        print(f"Error: the request to Slack failed ({type(e).__name__})")
        return None

    try:
        response = r.json()
    except ValueError:
        print(f"Error: Slack answered with the HTTP status {r.status_code} and not with JSON")
        return None

    if not isinstance(response, dict):
        print(f"Error: Slack answered with the HTTP status {r.status_code} and not with a JSON object")
        return None

    if not response.get('ok'):
        print('Error: ' + str(response.get('error', 'Slack did not accept the message')))
        return None

    return response.get('ts') or None


def redact(text: str) -> str:
    """The text on one line, without the values of the tokens."""
    for name in ('SLACK_TOKEN', 'API_TOKEN'):
        value = os.environ.get(name)
        if value:
            text = text.replace(value, '***')

    return ' '.join(text.split())


def main(arguments: List[str]) -> None:
    if os.environ.get('SLACK_TOKEN') is None or os.environ.get('SLACK_CHANNEL') is None:
        print('Error: Missing env variables SLACK_TOKEN or SLACK_CHANNEL')
        return

    if len(arguments) > 0:
        arg = arguments[0]
    else:
        print('Error: Missing argument. You can choose one of: start, end, error, configuration-error')
        return

    if requests is None:
        print('Error: The Python module requests is not installed (pip install requests)')
        return

    if arg == 'start':
        start_deploy()
        return

    if arg == 'end':
        end_deploy(Type.SUCCESS)
        return

    if arg == 'error':
        end_deploy(Type.ERROR)
        return

    if arg == 'configuration-error':
        stop_deploy(arguments[1] if len(arguments) > 1 else '')
        return


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except Exception as e:
        print(redact(f"Error: The Slack notification failed: {type(e).__name__}: {e}"))

    sys.exit(0)
