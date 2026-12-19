#!/bin/bash -e
SCENARIO_NAME="slack-configuration-consumers-invalid-name"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# deploy/parts/consumers.sh stops on the invalid names of consumers, its error is the [ERROR] mark followed by a line
# per name: Slack is notified that a check of the configuration stopped the deployment, with the first name as the reason.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

# The Slack notifications are sent by the stand-in of python (see lib/deploy-simulation/bin/python)
export SLACK_CHANNEL="C0123456789"

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
