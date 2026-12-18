#!/bin/bash -e
SCENARIO_NAME="ttfb-takeover"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The namespace already contains probes created by other means (without the labels of the package)
# and probes deployed by the package earlier. The check before the crons are locked reports what
# happens to them: ttfb-homepage is taken over as it is, ttfb-detail is taken over with another
# letter case of its type (its series start anew, a warning), ttfb-category is not configured and
# stays untouched, ttfb-old was deployed by the package and is deleted, ttfb-pre-list was deployed
# by the package and stays as it is (not reported), and the probe of another job is none of the
# business of the package (not reported).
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
    ["Pre-list"]="/sample-pre-list"
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|other|ttfb|myproject|Homepage"
    "ttfb-detail|other|ttfb|myproject|detail"
    "ttfb-category|other|ttfb|myproject|Category"
    "ttfb-old|package|ttfb|myproject|Old"
    "ttfb-pre-list|package|ttfb|myproject|Pre-list"
    "uptime-homepage|other|uptime|myproject|Homepage"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

