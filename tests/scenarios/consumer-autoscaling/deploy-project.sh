#!/bin/bash -e
SCENARIO_NAME="consumer-autoscaling"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Scenario-specific configuration
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
ENABLE_CONSUMER_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

# Autoscalers of the consumers left in the namespace by earlier deployments: consumer-order is still
# wanted and kept, consumer-stale is deleted before the configuration is applied, and so is
# consumer.order (it must not match the wanted consumer-order as a regular expression)
DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order"
    "horizontalpodautoscaler.autoscaling/consumer-stale"
    "horizontalpodautoscaler.autoscaling/consumer.order"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
