#!/bin/bash -e
SCENARIO_NAME="website-check-http-auth-skip"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The website answers 401 (custom HTTP auth): the check is skipped at once, without a repeated request.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_CURL_STATUSES=(401)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
