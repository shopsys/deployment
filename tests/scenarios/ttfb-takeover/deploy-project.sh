#!/bin/bash -e
SCENARIO_NAME="ttfb-takeover"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The namespace already contains probes created by other means (without the labels of the package)
# and probes created by the package earlier. The check before the crons are locked reports what
# happens to them:
# - ttfb-homepage is taken over as it is, it only loses a label set by kubectl apply (a warning),
# - ttfb-detail is taken over with another URL (reported without the credentials), its label set
#   by other means than kubectl apply stays (not reported),
# - ttfb-category is not configured and stays untouched,
# - myproject-pre-list measures what the generated ttfb-pre-list does (a warning),
# - ttfb-old was created by the package and is deleted,
# - ttfb-pre-list was created by the package and stays as it is (not reported),
# - ttfb-article was created by the package with another letter case of its type (a warning),
# - ttfb-catalog is taken over, its last applied configuration cannot be read (a warning),
# - ttfb-legacy and ttfb-foreign carry only one of the labels of the package, so they are not its
#   probes and stay untouched,
# - the probe of another job is none of the business of the package (not reported).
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
    ["Article"]="/sample-article"
    ["Catalog"]="/catalog"
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|other|ttfb|myproject|Homepage|applied:release=prometheus|https://www.example.com/"
    "ttfb-detail|other|ttfb|myproject|Detail|team=web"
    "ttfb-category|other|ttfb|myproject|Category||https://www.example.com/sample-category"
    "myproject-pre-list|other|ttfb|myproject|Pre-list||https://www.example.com/sample-pre-list"
    "ttfb-old|package|ttfb|myproject|Old||https://www.example.com/old"
    "ttfb-pre-list|package|ttfb|myproject|Pre-list||https://www.example.com/sample-pre-list"
    "ttfb-article|package|ttfb|myproject|article||https://www.example.com/sample-article"
    "ttfb-catalog|other|ttfb|myproject|Catalog|broken-annotation|https://www.example.com/catalog"
    "ttfb-legacy|managed-by-only|ttfb|myproject|Legacy"
    "ttfb-foreign|component-only|ttfb|myproject|Foreign"
    "uptime-homepage|other|uptime|myproject|Homepage"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

