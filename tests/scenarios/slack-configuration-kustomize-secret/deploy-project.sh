#!/bin/bash -e
SCENARIO_NAME="slack-configuration-kustomize-secret"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A patch of the project writes env as a map, kustomize refuses it and quotes the patch with the password in its error.
# The error stays in the log of the job, Slack gets only the first line of the message of the package as the reason.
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
