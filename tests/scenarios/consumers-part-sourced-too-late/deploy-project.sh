#!/bin/bash -e
SCENARIO_NAME="consumers-part-sourced-too-late"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# consumers.sh sourced after environment-variables.sh would generate consumers without the
# environment variables (no database, no transport), so it fails.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

function run_generate_with_late_consumers_part() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_with_late_consumers_part ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
