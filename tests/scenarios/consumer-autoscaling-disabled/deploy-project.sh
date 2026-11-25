#!/bin/bash -e
SCENARIO_NAME="consumer-autoscaling-disabled"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Scenario-specific configuration
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

# ENABLE_CONSUMER_AUTOSCALING is not set (the kill switch): the autoscalers of the consumers
# deployed earlier are all deleted
DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order"
    "horizontalpodautoscaler.autoscaling/consumer-product-recalculation"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
