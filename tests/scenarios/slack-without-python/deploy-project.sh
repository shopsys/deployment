#!/bin/bash -e
SCENARIO_NAME="slack-without-python"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Neither python nor pip is on PATH: the installation of requests and every notification print a warning, the
# deployment goes on and passes.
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
DEPLOY_SIMULATION_WITHOUT_PYTHON=1

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
