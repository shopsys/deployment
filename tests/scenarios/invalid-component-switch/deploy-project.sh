#!/bin/bash -e
SCENARIO_NAME="invalid-component-switch"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A switch is 1 or 0, a habitual "false" is refused before it is interpreted one way or the other
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
export STOREFRONT_ENABLED=false
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
