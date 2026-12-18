#!/bin/bash -e
SCENARIO_NAME="ttfb-template-missing"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The probe template is missing in the prepared configuration. No probe is generated (a warning),
# and the probes created before are kept.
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
    "ttfb-homepage|package|ttfb|myproject|Homepage||https://www.example.com/"
)

case "$1" in
    "merge") run_merge ;;
    "generate")
        rm "${CONFIGURATION_TARGET_PATH}/manifest-templates/probe.template.yaml"
        run_generate
        ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

