#!/bin/bash -e
SCENARIO_NAME="ttfb-all-skipped-without-crd"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The only configured probe is skipped with a warning and the cluster does not know the Probe
# CRD. No probe is deployed, so the failed check does not stop the deployment.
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

declare -A TTFB_PROBES=(
    ["Pre list"]="/sample-pre-list"
)

DEPLOY_SIMULATION_FAIL=(
    "kubectl get probes.monitoring.coreos.com *"
    "kubectl delete probes.monitoring.coreos.com *"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

