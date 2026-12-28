#!/bin/bash -e
SCENARIO_NAME="switches-in-other-notation-production"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Every switch has the value that differs from its default, so one that is not read in the other notation changes the output
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=true
export USING_CLOUDFLARE=yes
export MCP_INGRESS_ENABLED=false
export GOTENBERG_ENABLED=false
export DOWNSCALE_RESOURCE=true
export GCLOUD_DEPLOY=1
export GCLOUD_CONTAINER_REGISTRY_EMAIL="deploy@example.com"
export GCLOUD_CONTAINER_REGISTRY_ACCOUNT="test-account-key"
export DISABLE_WEBSITE_RUNNING_CHECK=1
ENABLE_AUTOSCALING=0
ENABLE_CONSUMER_AUTOSCALING=1

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_FIRST_DEPLOY="false"

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
