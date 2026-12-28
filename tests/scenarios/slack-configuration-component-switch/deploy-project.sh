#!/bin/bash -e
SCENARIO_NAME="slack-configuration-component-switch"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The parts stop on a switch that is neither on nor off while they prepare the manifests: Slack is notified that a check of the
# configuration stopped the deployment, with the error as the reason.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
export STOREFRONT_ENABLED=off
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
