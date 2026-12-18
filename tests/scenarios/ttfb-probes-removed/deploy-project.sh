#!/bin/bash -e
SCENARIO_NAME="ttfb-probes-removed"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project removed all its probes from TTFB_PROBES. The probes deployed by the package earlier
# are deleted (and reported by the check), the probe created by other means is left in the namespace
# and is not reported, as no probe is configured to compare it with.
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

declare -A TTFB_PROBES=()

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|package|ttfb|myproject|Homepage"
    "ttfb-detail|package|ttfb|myproject|Detail"
    "ttfb-category|other|ttfb|myproject|Category"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

