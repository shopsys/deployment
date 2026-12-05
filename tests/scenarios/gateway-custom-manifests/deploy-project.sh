#!/bin/bash -e
SCENARIO_NAME="gateway-custom-manifests"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Project customizing the published routes (see orchestration/kubernetes/gateway/ of the scenario):
# - http-route-feeds.yaml and snippets-filter-feeds.yaml are plain manifests deployed as
#   they are, only the placeholders are replaced,
# - .http-route.yaml overrides the template of the main route with an additional filter
#   (the HTTP basic auth filters must still be appended),
# - .http-route-static.yaml is a custom template rendered below for a hostname of its own.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=0
export GATEWAY_API_ENABLED=1
export WHITELIST_IPS="10.0.0.0/8"
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

function run_generate_with_custom_route() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"

    gateway_publish_hostname "static.example.com"
    gateway_render_route ".http-route-static.yaml" "static" "" "HOSTNAME=static.example.com"

    source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"
}

case "$1" in
    "generate") run_merge; run_generate_with_custom_route ;;
    *) echo "Usage: $0 generate"; exit 1 ;;
esac
