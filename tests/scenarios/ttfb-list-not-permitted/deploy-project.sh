#!/bin/bash -e
SCENARIO_NAME="ttfb-list-not-permitted"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The probes in the namespace cannot be listed (a missing permission or a cluster without the Probe
# CRD), the deployment of a project with configured probes stops before the crons are locked.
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

# one probe is skipped with a warning, the other one is deployed, so the failed check stops the deployment
declare -A TTFB_PROBES=(
    ["Homepage"]=""
    ["Pre list"]="/sample-pre-list"
)

DEPLOY_SIMULATION_FAIL=("kubectl get probes.monitoring.coreos.com *")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

