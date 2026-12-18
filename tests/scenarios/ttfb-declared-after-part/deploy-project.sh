#!/bin/bash -e
SCENARIO_NAME="ttfb-declared-after-part"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# TTFB_PROBES is declared after deploy/parts/probes.sh is sourced. The part saw no probes, so none
# would be deployed and those deployed before would be deleted: the deployment stops before
# anything is deployed.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=false
export STOREFRONT_ENABLED=0
export GOTENBERG_ENABLED=0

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

DEPLOY_SIMULATIONS=(continuous-deploy)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|package|ttfb|myproject|Homepage||https://www.example.com"
)

function run_generate_with_probes_declared_late() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"
    source "${DEPLOY_TARGET_PATH}/parts/probes.sh"

    declare -A TTFB_PROBES=(
        ["Homepage"]=""
    )

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_with_probes_declared_late ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

