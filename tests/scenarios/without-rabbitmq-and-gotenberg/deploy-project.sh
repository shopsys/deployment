#!/bin/bash -e
SCENARIO_NAME="without-rabbitmq-and-gotenberg"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# A project with the Storefront but without RabbitMQ and Gotenberg, in production with the resources
# downscaled (DOWNSCALE_RESOURCE) and without autoscaling. Its consumers use the Doctrine transport.
# GOTENBERG_DSN still points at the Gotenberg of the project, which is reported. The RabbitMQ
# management part is loaded and skipped. RabbitMQ and Gotenberg were deployed before and are
# reported as left behind.
# - patches/migrate-application/rabbitmq-storage.yaml patches RabbitMQ: it is not applied
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
export DOWNSCALE_RESOURCE=1
export RABBITMQ_ENABLED=0
export GOTENBERG_ENABLED=0
ENABLE_AUTOSCALING=false

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=(
    "email:email_transport:1"
    "order:order_transport:2"
)

ENVIRONMENT_VARIABLES["MESSENGER_TRANSPORT_DSN"]="doctrine://default"
ENVIRONMENT_VARIABLES["GOTENBERG_DSN"]="http://gotenberg:3000"

VARS=(
    TAG
    STOREFRONT_TAG
    PROJECT_NAME
    BASE_PATH
)

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "statefulset.apps/rabbitmq"
    "service/rabbitmq"
    "ingress.networking.k8s.io/rabbitmq-domain"
    "persistentvolumeclaim/rabbitmq-data-rabbitmq-0"
    "deployment.apps/gotenberg"
    "service/gotenberg"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
