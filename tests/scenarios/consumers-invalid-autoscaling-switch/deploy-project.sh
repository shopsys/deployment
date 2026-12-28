#!/bin/bash -e
SCENARIO_NAME="consumers-invalid-autoscaling-switch"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A value that means neither on nor off: taken as disabled it would silently delete the deployed autoscalers
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
ENABLE_CONSUMER_AUTOSCALING=on

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
