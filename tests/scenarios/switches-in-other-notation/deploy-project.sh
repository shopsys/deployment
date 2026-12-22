#!/bin/bash -e
SCENARIO_NAME="switches-in-other-notation"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# development-with-cloudflare with the switches written the other way (true for 1, 0 for false) and with the defaults set
# explicitly. scripts/boolean-switches checks that the expected files of both scenarios are the same.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=false
export USING_CLOUDFLARE=true
export MCP_INGRESS_ENABLED=Yes
export STOREFRONT_ENABLED=true
export RABBITMQ_ENABLED=TRUE
export GOTENBERG_ENABLED=" yes"
export TTFB_PROBES_ENABLED=true
export DISPLAY_FINAL_CONFIGURATION=no
export DOWNSCALE_RESOURCE=false
export GCLOUD_DEPLOY=0
export DISABLE_WEBSITE_RUNNING_CHECK=0
export SLACK_DISABLE_CHANGES=false
export WHITELIST_IPS="10.0.0.0/8,192.168.0.0/16"
ENABLE_AUTOSCALING=1
ENABLE_CONSUMER_AUTOSCALING=0

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
