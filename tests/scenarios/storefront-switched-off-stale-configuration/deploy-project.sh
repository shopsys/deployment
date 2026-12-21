#!/bin/bash -e
SCENARIO_NAME="storefront-switched-off-stale-configuration"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The Storefront is switched off, but the project kept configuration depending on it:
# - its overridden webserver kustomization lists the Storefront under another path
#   (deployments/storefront-deployment.yaml, a copy kept by the project), which the deployment
#   cannot remove, with the image placeholder {{STOREFRONT_TAG}} no longer in VARS,
# - the same kustomization lists a copy of the PodDisruptionBudget of the Storefront (deployments/storefront-pdb.yaml),
# - its nginx.yaml (the test fixture) still proxies to storefront:3000.
# The deployment stops before anything is deployed instead of deploying a Storefront it never waits for.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
export STOREFRONT_ENABLED=0
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

VARS=(
    TAG
    PROJECT_NAME
    BASE_PATH
    RABBITMQ_DEFAULT_USER
    RABBITMQ_DEFAULT_PASS
    RABBITMQ_IP_WHITELIST
)

DEPLOY_SIMULATIONS=(continuous-deploy)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
