#!/bin/bash -e
SCENARIO_NAME="first-deploy-not-set"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A project may remove FIRST_DEPLOY once it is deployed
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_FIRST_DEPLOY=""

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
