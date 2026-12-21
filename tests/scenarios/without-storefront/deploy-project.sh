#!/bin/bash -e
SCENARIO_NAME="without-storefront"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A current project without the Storefront (its front end is rendered by the application), with
# RabbitMQ, consumers and Gotenberg, in production with autoscaling. It used to deploy by a fork of
# deploy.sh and still sets USING_STOREFRONT of it. The Storefront was deployed before and is reported
# as left behind.
# - patches/webserver/storefront-translations-init-container.yaml patches the Storefront: it is not
#   applied, the init container listed in STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS gets the
#   variables anyway (the manifest is not deployed)
# - patches/webserver/php-fpm-resources.yml patches PHP-FPM and is applied
# - STOREFRONT_CPU_REQUEST and STOREFRONT_ENVIRONMENT_VARIABLES are ignored, STOREFRONT_TAG is not in VARS
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
export STOREFRONT_ENABLED=0
ENABLE_AUTOSCALING=true
USING_STOREFRONT=false
PHP_FPM_CPU_REQUEST="500m"
STOREFRONT_CPU_REQUEST="250m"

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

STOREFRONT_ENVIRONMENT_VARIABLES["GTM_ID"]="GTM-IGNORED"

STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
    "patches/webserver/storefront-translations-init-container.yaml:download-translations"
)

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
    RABBITMQ_DEFAULT_USER
    RABBITMQ_DEFAULT_PASS
    RABBITMQ_IP_WHITELIST
)

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "deployment.apps/storefront"
    "service/storefront"
    "poddisruptionbudget.policy/storefront"
    "horizontalpodautoscaler.autoscaling/storefront"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
