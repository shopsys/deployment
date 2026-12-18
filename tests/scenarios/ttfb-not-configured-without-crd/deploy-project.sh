#!/bin/bash -e
SCENARIO_NAME="ttfb-not-configured-without-crd"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project sources deploy/parts/probes.sh, but configures no probes, and the cluster does not
# know the Probe resource (or the account has no permissions for it). Nothing is to be deployed, so
# the check and the deletion are skipped and the deployment goes on.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=false
export STOREFRONT_ENABLED=0
export GOTENBERG_ENABLED=0

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
    RABBITMQ_DEFAULT_USER
    RABBITMQ_DEFAULT_PASS
    RABBITMQ_IP_WHITELIST
)

DEPLOY_SIMULATIONS=(continuous-deploy)

DEPLOY_SIMULATION_FAIL=(
    "kubectl get probes.monitoring.coreos.com *"
    "kubectl delete probes.monitoring.coreos.com *"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

