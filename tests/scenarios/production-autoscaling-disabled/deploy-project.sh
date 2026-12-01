#!/bin/bash -e
SCENARIO_NAME="production-autoscaling-disabled"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Autoscaling is enabled by default - this covers the off switch: no autoscaler is generated
# and both deployments keep the number of replicas defined in their manifests
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=false

# must be ignored when autoscaling is disabled
MIN_PHP_FPM_REPLICAS=6
MAX_PHP_FPM_REPLICAS=8
MIN_STOREFRONT_REPLICAS=6
MAX_STOREFRONT_REPLICAS=8

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "generate") run_merge; run_generate ;;
    *) echo "Usage: $0 generate"; exit 1 ;;
esac
