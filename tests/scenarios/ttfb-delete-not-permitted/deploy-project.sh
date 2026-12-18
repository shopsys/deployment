#!/bin/bash -e
SCENARIO_NAME="ttfb-delete-not-permitted"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The account may not delete probes: the deployment would not be able to delete a probe that is no
# longer configured, so it stops before the crons are locked.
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

DEPLOY_SIMULATION_FAIL=("kubectl delete probes.monitoring.coreos.com * --dry-run=server")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

