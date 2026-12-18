#!/bin/bash -e
SCENARIO_NAME="ttfb-takeover-changes-series"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A probe created by other means is configured with another letter case of its type. Taking it
# over would end its series and start new ones, so the deployment stops before the crons are
# locked and says how to keep the series. The other probe is reported as taken over.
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
    ["Homepage"]="/"
    ["Detail"]="/sample-product"
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|other|ttfb|myproject|Homepage||https://www.example.com/"
    "ttfb-detail|other|ttfb|myproject|detail||https://www.example.com/sample-product"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

