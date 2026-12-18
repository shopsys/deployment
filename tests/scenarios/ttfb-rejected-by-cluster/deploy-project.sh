#!/bin/bash -e
SCENARIO_NAME="ttfb-rejected-by-cluster"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The cluster refuses the probes (the Probe CRD is missing, the account is not allowed to create
# them, ...). They are applied together with the webserver, so the deployment has to stop before the
# crons are locked and anything is applied, not in the middle.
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
    ["Homepage"]=""
    ["Detail"]="/sample-product"
)

# kubectl quotes the object it could not apply in its error, with the credentials of the URL
FORCE_HTTP_AUTH_IN_PRODUCTION=(DOMAIN_HOSTNAME_1)

DEPLOY_SIMULATION_FAIL=("kubectl apply --dry-run=server *probes/probe-*")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

