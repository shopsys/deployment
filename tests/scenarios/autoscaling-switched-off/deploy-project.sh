#!/bin/bash -e
SCENARIO_NAME="autoscaling-switched-off"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# ENABLE_AUTOSCALING was true in an earlier deployment, the autoscalers of PHP-FPM and the Storefront are
# still in the namespace and are reported, not deleted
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
