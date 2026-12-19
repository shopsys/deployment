#!/bin/bash -e
SCENARIO_NAME="slack-configuration-missing-variable"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# S3_ENDPOINT is required by deploy/parts/kubernetes-variables.sh: assertVariable stops the deployment with the exit
# status 2, and Slack is notified that a check of the configuration stopped the deployment.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
unset S3_ENDPOINT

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
