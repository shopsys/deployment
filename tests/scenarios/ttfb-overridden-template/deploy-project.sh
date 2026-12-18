#!/bin/bash -e
SCENARIO_NAME="ttfb-overridden-template"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project overrides the probe template: it has no labels of the package (the deletion of the
# probes no longer configured depends on them, so they are set anyway) and adds the label the
# existing probe has from kubectl apply, so taking the probe over is not reported as losing it.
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
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|other|ttfb|myproject|Homepage|applied:release=prometheus|https://www.example.com/"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

