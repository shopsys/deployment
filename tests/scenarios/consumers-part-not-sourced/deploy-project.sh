#!/bin/bash -e
SCENARIO_NAME="consumers-part-not-sourced"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project added consumers.yaml and removed DEFAULT_CONSUMERS, but did not source
# deploy/parts/consumers.sh: no consumer would be deployed and their autoscalers would be deleted as
# no longer deployed, so the validation of the configuration stops the deploy.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
export STOREFRONT_ENABLED=0
export GOTENBERG_ENABLED=0
ENABLE_CONSUMER_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
    RABBITMQ_DEFAULT_USER
    RABBITMQ_DEFAULT_PASS
    RABBITMQ_IP_WHITELIST
)

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order"
)

function run_generate_without_consumers_part() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_without_consumers_part ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
