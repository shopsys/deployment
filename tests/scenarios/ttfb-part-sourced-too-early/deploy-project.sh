#!/bin/bash -e
SCENARIO_NAME="ttfb-part-sourced-too-early"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# deploy/parts/probes.sh needs the name and the environment of the project, which
# deploy/parts/kubernetes-variables.sh derives from PROJECT_NAME: sourced before it, the generation
# fails with an explanation.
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

declare -A TTFB_PROBES=(
    ["Homepage"]=""
)

function run_generate_with_probes_part_too_early() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/probes.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_with_probes_part_too_early ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

