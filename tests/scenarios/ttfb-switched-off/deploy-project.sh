#!/bin/bash -e
SCENARIO_NAME="ttfb-switched-off"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The probes are switched off by TTFB_PROBES_ENABLED=0: TTFB_PROBES is not read at all, so declaring
# it after deploy/parts/probes.sh does not stop the deployment (unlike ttfb-declared-after-part). None
# is generated, and the probes of the namespace are neither checked nor deleted (the cluster would
# refuse both here).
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

TTFB_PROBES_ENABLED=0

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|package|ttfb|myproject|Homepage||https://www.example.com/"
    "ttfb-old|package|ttfb|myproject|Old||https://www.example.com/old"
)

DEPLOY_SIMULATION_FAIL=(
    "kubectl get probes.monitoring.coreos.com *"
    "kubectl delete probes.monitoring.coreos.com *"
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
        ["Homepage"]="/"
    )

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_with_probes_declared_late ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
