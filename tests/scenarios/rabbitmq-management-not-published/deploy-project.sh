#!/bin/bash -e
SCENARIO_NAME="rabbitmq-management-not-published"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project does not source deploy/parts/domain-rabbitmq-management.sh, so the RabbitMQ
# management Ingress has no hostname. It is not applied (it would be a catch-all of the ingress
# class), RabbitMQ itself is deployed. The catch-all Ingress applied by an earlier deployment is
# reported with the command deleting it. Covers a project without autoscaling as well.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=false

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "ingress.networking.k8s.io/rabbitmq-domain"
)

function run_generate_without_rabbitmq_management() {
    source "${DEPLOY_TARGET_PATH}/functions.sh"
    source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
    source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/kubernetes-variables.sh"
    source "${DEPLOY_TARGET_PATH}/parts/cron.sh"
    source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"

    simulate_deploy
}

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate_without_rabbitmq_management ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
