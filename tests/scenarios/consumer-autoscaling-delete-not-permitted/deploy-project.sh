#!/bin/bash -e
SCENARIO_NAME="consumer-autoscaling-delete-not-permitted"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The deploy account has no permission to delete the autoscalers and one of them is no longer
# deployed: the dry run of its deletion before the crons are locked fails, so nothing is locked,
# deleted nor applied.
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

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order"
    "horizontalpodautoscaler.autoscaling/consumer-stale"
)
DEPLOY_SIMULATION_FAIL=("kubectl delete * --dry-run=server *")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
