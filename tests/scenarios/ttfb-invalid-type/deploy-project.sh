#!/bin/bash -e
SCENARIO_NAME="ttfb-invalid-type"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Some of the probe types are invalid: the probes are skipped with a warning, the valid ones are
# deployed (a type of 58 characters is the longest one, its probe has a name of 63 characters) and
# nothing is deleted, so the mistake does not delete ttfb-pre-list, which may be the probe the
# mistyped type stands for.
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
    ["Homepage"]=""
    ["Pre list"]="/sample-pre-list"
    ["-Detail"]="/sample-product"
    ["Double--hyphen"]="/sample"
    ["Type-of-59-characters-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"]="/sample"
    ["Type-of-58-characters-xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"]="/sample"
    ["Under_score"]="/sample"
    ["Trailing-"]="/sample"
    ["Dot.type"]="/sample"
    ["Whole-url"]="https://other.example.com/sample"
)

DEPLOY_SIMULATION_EXISTING_PROBES=(
    "ttfb-homepage|package|ttfb|myproject|Homepage"
    "ttfb-pre-list|package|ttfb|myproject|Pre-list"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac

