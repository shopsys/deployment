#!/bin/bash -e
SCENARIO_NAME="older-project-without-optional-components"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# An older application migrated to the package: a Twig front end without the Storefront (its own
# nginx.yaml does not proxy to it), no asynchronous processing (no RabbitMQ, no consumers), no PDF
# generation (no Gotenberg) and nothing published without HTTP basic auth (no MCP). On a devel
# cluster with autoscaling, the switched off components are neither deployed, downscaled, waited
# for nor autoscaled, and they need neither their image nor their credentials in VARS. The earlier
# deployment of the environment left the components behind, they are reported with the command
# deleting them. The project still sets USING_STOREFRONT of its former deployment.
#
# It deploys its own Redis for sessions, added to the migrate-application kustomizations after the
# parts by the former sed idiom: the kustomizations stay valid after the components are removed.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=0
export STOREFRONT_ENABLED=0
export RABBITMQ_ENABLED=0
export GOTENBERG_ENABLED=0
export MCP_INGRESS_ENABLED=0
export WHITELIST_IPS="10.0.0.0/8"
ENABLE_AUTOSCALING=true
USING_STOREFRONT=false

declare -A CRON_INSTANCES=(
    ["cron-default"]='*/5 * * * *'
    ["cron-export"]='*/10 * * * *'
)

DEFAULT_CONSUMERS=()

unset 'ENVIRONMENT_VARIABLES[MESSENGER_TRANSPORT_DSN]'

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
)

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "deployment.apps/storefront"
    "service/storefront"
    "horizontalpodautoscaler.autoscaling/storefront"
    "statefulset.apps/rabbitmq"
    "service/rabbitmq"
    "ingress.networking.k8s.io/rabbitmq-domain"
    "persistentvolumeclaim/rabbitmq-data-rabbitmq-0"
    "deployment.apps/gotenberg"
    "service/gotenberg"
)

function run_generate_with_redis_sessions() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"

    for KUSTOMIZE_FOLDER in continuous-deploy first-deploy first-deploy-with-demo-data; do
        sed -i "/resources:/a\    - ../../../deployments/redis-sessions.yaml" "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/${KUSTOMIZE_FOLDER}/kustomization.yaml"
    done

    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_with_redis_sessions ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
