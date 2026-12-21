#!/bin/bash -e
SCENARIO_NAME="first-deploy-refused-in-production"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# FIRST_DEPLOY=1 left in the variables of a running production would drop the tables of its database, also when
# both switches are written in the other notation
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=true
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_FIRST_DEPLOY="true"

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
