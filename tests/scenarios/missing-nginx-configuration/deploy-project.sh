#!/bin/bash -e
SCENARIO_NAME="missing-nginx-configuration"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project has no orchestration/kubernetes/configmap/nginx.yaml (the package does not ship it
# since v5.0.0), so the webserver kustomization cannot be built. The deployment stops before
# anything is deployed instead of after the migrations.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)

function run_merge_without_nginx_configuration() {
    run_merge

    # the test fixture provides nginx.yaml to every scenario
    rm "${CONFIGURATION_TARGET_PATH}/configmap/nginx.yaml"
}

case "$1" in
    "merge") run_merge_without_nginx_configuration ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
