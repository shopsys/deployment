#!/bin/bash -e
SCENARIO_NAME="invalid-website-check-switch"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The switch is read after the application is migrated and rolled out, so it has to be checked before the deployment starts
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
export DISABLE_WEBSITE_RUNNING_CHECK=off
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
