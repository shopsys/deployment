#!/bin/bash -e
SCENARIO_NAME="consumers-list-of-non-maps"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Items that are not maps would fail the first yq expression reading their keys with an unreadable error.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
