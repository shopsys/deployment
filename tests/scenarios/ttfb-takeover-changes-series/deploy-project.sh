#!/bin/bash -e
SCENARIO_NAME="ttfb-takeover-changes-series"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Probes created by other means differ from the generated ones in what identifies their series:
# the letter case of the type, the project label, the job name, a type other than the name of the
# probe says, a label of the target set by kubectl apply. Taking them over would end their
# series and start new ones, so the deployment stops before the crons are locked and says how to
# keep the series. The probe that keeps its series is reported as taken over.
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
    ["Search"]="/search"
    ["Blog"]="/blog"
    ["Catalog"]="/catalog"
    ["Product"]="/product"
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|other|ttfb|myproject|Homepage||https://www.example.com/"
    "ttfb-detail|other|ttfb|myproject|detail||https://www.example.com/sample-product"
    "ttfb-search|other|ttfb|eshop|Search||https://www.example.com/search"
    "ttfb-blog|other|blackbox|myproject|Blog||https://www.example.com/blog"
    "ttfb-catalog|other|ttfb|myproject|Catalog|applied-target:env=prod|https://www.example.com/catalog"
    "ttfb-product|other|ttfb|myproject|Goods||https://www.example.com/product"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

