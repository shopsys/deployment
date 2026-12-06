#!/bin/bash -e
SCENARIO_NAME="custom-image-versions"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Scenario-specific configuration
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=0

# Images set in deploy-project.sh (REDIS_VERSION is not set, its default is used)
NGINX_VERSION='nginx:1.31.2-alpine'
REDIS_EXPORTER_VERSION='oliver006/redis_exporter:v1.67.0'

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "generate") run_merge; run_generate ;;
    *) echo "Usage: $0 generate"; exit 1 ;;
esac
