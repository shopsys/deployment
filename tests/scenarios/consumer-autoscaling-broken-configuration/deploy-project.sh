#!/bin/bash -e
SCENARIO_NAME="consumer-autoscaling-broken-configuration"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A resource registered twice fails the build of the migrate-application configuration. The
# deployment stops before anything is deployed: the autoscalers of the consumers are neither
# listed nor deleted (consumer-stale stays) and nothing is applied.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
ENABLE_CONSUMER_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEPLOY_SIMULATIONS=(continuous-deploy)

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order"
    "horizontalpodautoscaler.autoscaling/consumer-stale"
)

function merge_with_resource_registered_twice() {
    run_merge

    sed -i '/resources:/a\    - ../../../deployments/redis.yaml' "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/continuous-deploy/kustomization.yaml"
}

case "$1" in
    "merge") merge_with_resource_registered_twice ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
