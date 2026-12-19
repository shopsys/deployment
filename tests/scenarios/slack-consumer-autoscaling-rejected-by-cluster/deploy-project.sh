#!/bin/bash -e
SCENARIO_NAME="slack-consumer-autoscaling-rejected-by-cluster"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The API server rejects a generated autoscaler (e.g. minReplicas 0 on a cluster without the
# HPAScaleToZero feature gate): the dry run before the crons are locked fails, so nothing is locked,
# deleted nor applied. The namespace was created already, so Slack is notified of an error (after the start message), not
# of a stop by a check of the configuration.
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

# The Slack notifications are sent by the stand-in of python (see lib/deploy-simulation/bin/python)
export SLACK_CHANNEL="C0123456789"

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order"
    "horizontalpodautoscaler.autoscaling/consumer-stale"
)
DEPLOY_SIMULATION_FAIL=("kubectl apply --dry-run=server *")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
