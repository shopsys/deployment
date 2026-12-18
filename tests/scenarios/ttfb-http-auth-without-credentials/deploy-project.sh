#!/bin/bash -e
SCENARIO_NAME="ttfb-http-auth-without-credentials"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The probed domain is behind HTTP auth, but HTTP_AUTH_CREDENTIALS is not set: no probe is generated
# (a warning) and the probes deployed earlier are kept.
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

FORCE_HTTP_AUTH_IN_PRODUCTION=(DOMAIN_HOSTNAME_1)

declare -A TTFB_PROBES=(
    ["Homepage"]=""
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|package|ttfb|myproject|Homepage"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

