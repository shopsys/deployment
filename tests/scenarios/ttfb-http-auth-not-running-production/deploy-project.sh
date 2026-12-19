#!/bin/bash -e
SCENARIO_NAME="ttfb-http-auth-not-running-production"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The environment of the project is prod, but RUNNING_PRODUCTION is 0 (a project before its
# launch): every domain is behind HTTP auth, so the credentials are embedded into the URLs.
# The password is "-n" (see env.sh), which an echo in urlEncode would take as its option.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=0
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
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
