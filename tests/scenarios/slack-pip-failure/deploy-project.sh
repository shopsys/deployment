#!/bin/bash -e
SCENARIO_NAME="slack-pip-failure"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# pip install requests fails when functions.sh is sourced (in the merge and in the generation): a warning is
# printed and the deployment goes on with its notifications.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

# The Slack notifications are sent by the stand-in of python (see lib/deploy-simulation/bin/python)
export SLACK_CHANNEL="C0123456789"

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_FAIL=("pip install requests")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
