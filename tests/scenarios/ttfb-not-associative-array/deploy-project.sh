#!/bin/bash -e
SCENARIO_NAME="ttfb-not-associative-array"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# TTFB_PROBES is declared without "declare -A", so bash reads it as an indexed array with the
# single element 0. Deploying it would create the probe ttfb-0 and delete the probes the package
# created before, so the deployment stops while the probes are being prepared.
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

TTFB_PROBES=(
    ["Homepage"]="/"
    ["Detail"]="/sample-product"
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|package|ttfb|myproject|Homepage"
    "ttfb-detail|package|ttfb|myproject|Detail"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

