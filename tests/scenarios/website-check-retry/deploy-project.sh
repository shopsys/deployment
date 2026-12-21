#!/bin/bash -e
SCENARIO_NAME="website-check-retry"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The first request of the check of the website fails and the second one succeeds: the check is repeated and the deployment succeeds.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_CURL_STATUSES=(503 200)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
