#!/bin/bash -e
SCENARIO_NAME="unreplaced-placeholders"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# VARS lacks STOREFRONT_TAG and the RabbitMQ credentials, so their placeholders stay in the
# manifests. The image of the Storefront could not be pulled, the deployment stops before anything
# is deployed. The credentials of RabbitMQ are only reported, a project may run like that.
# The project still sets USING_STOREFRONT=false of its former deployment instead of
# STOREFRONT_ENABLED=0, which is reported.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
USING_STOREFRONT=false

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
    RABBITMQ_IP_WHITELIST
)

DEPLOY_SIMULATIONS=(continuous-deploy)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
