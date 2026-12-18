#!/bin/bash -e
SCENARIO_NAME="ttfb-default-domain"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Scenario-specific configuration
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

# TTFB probes against the default domain (DOMAIN_HOSTNAME_1 = www.example.com).
# "Pre-list" covers a type with a hyphen and upper case letter - the "type"
# label keeps the original form, the resource is named "ttfb-pre-list".
declare -A TTFB_PROBES=(
    ["Homepage"]="/"
    ["Detail"]="/sample-product"
    ["Category"]="/sample-category"
    ["Pre-list"]="/sample-pre-list"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
