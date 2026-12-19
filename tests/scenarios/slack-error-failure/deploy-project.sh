#!/bin/bash -e
SCENARIO_NAME="slack-error-failure"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The migration fails and so does the notification of the error: a warning is printed and the deployment still
# ends with the exit status 1.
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
DEPLOY_SIMULATION_FAIL=(
    "kubectl wait --for=condition=complete job/migrate-application *"
    "python error"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
