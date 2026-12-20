#!/bin/bash -e
SCENARIO_NAME="slack-notifications"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A deployment with SLACK_CHANNEL installs requests (pip) when functions.sh is sourced, in the merge and in the
# generation, and notifies Slack that it started and that it ended.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

# The Slack notifications are sent by the stand-in of python (see lib/deploy-simulation/bin/python)
export SLACK_CHANNEL="C0123456789"

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
