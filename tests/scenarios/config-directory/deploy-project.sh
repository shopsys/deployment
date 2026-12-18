#!/bin/bash -e
SCENARIO_NAME="config-directory"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# An older application keeping its configuration in app/config (CONFIG_DIRECTORY), with its
# domains in app/config/domains_urls.yml: the file is generated there and mounted to the same path
# of the containers. Without the optional components and autoscaling, in production.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
export STOREFRONT_ENABLED=0
export RABBITMQ_ENABLED=0
export GOTENBERG_ENABLED=0
ENABLE_AUTOSCALING=false

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

unset 'ENVIRONMENT_VARIABLES[MESSENGER_TRANSPORT_DSN]'

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
