#!/bin/bash -e
SCENARIO_NAME="slack-configuration-error-failure"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# VARS lacks TAG, so the validation of the configuration stops the deployment, and the Slack notification of the stopped
# check fails: the errors of the check are printed, then the warning, and the deployment still ends with the exit
# status 1.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

VARS=(
    STOREFRONT_TAG
    PROJECT_NAME
    BASE_PATH
    RABBITMQ_DEFAULT_USER
    RABBITMQ_DEFAULT_PASS
    RABBITMQ_IP_WHITELIST
)

# The Slack notifications are sent by the stand-in of python (see lib/deploy-simulation/bin/python)
export SLACK_CHANNEL="C0123456789"

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_FAIL=("python configuration-error *")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
