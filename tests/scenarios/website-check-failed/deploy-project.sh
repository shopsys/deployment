#!/bin/bash -e
SCENARIO_NAME="website-check-failed"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Every request of the check of the website fails: the error of the last attempt is reported, Slack is notified and the deployment ends with the exit status 1.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

export SLACK_CHANNEL="C0123456789"

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_CURL_STATUSES=(503)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
