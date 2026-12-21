#!/bin/bash -e
SCENARIO_NAME="autoscaling-switched-off-own-autoscaler"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project deploys the autoscaler of PHP-FPM itself (orchestration/kubernetes/resources/webserver/), so it is not reported
# as one it no longer deploys; the autoscaler of the Storefront is still reported
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=false

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/webserver-php-fpm"
    "horizontalpodautoscaler.autoscaling/storefront"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
