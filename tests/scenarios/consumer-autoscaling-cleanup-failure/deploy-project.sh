#!/bin/bash -e
SCENARIO_NAME="consumer-autoscaling-cleanup-failure"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The autoscaler of a consumer that is no longer autoscaled passes the dry run of its deletion, but
# its deletion fails: the deploy stops before the configuration is applied (the crons are locked by
# then), a stale autoscaler must not be left fighting the static replicas silently.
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
    "horizontalpodautoscaler.autoscaling/consumer-stale"
    "horizontalpodautoscaler.autoscaling/consumer-another-stale"
    "horizontalpodautoscaler.autoscaling/consumer-order"
)
DEPLOY_SIMULATION_FAIL=("kubectl delete horizontalpodautoscaler.autoscaling/consumer-stale --namespace=*")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
