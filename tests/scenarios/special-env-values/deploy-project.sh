#!/bin/bash -e
SCENARIO_NAME="special-env-values"
source "$(dirname "$0")/../../lib/scenario-base.sh"

DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

# A quote and line breaks have to survive the shell script of the cron-env configmap
ENVIRONMENT_VARIABLES["QUOTE_VALUE"]="it's"
ENVIRONMENT_VARIABLES["MULTILINE_VALUE"]=$'line 1\nline 2'

# The Storefront variables are checked for emptiness the same way as the application ones
STOREFRONT_ENVIRONMENT_VARIABLES["SPACES_VALUE"]="a b"
STOREFRONT_ENVIRONMENT_VARIABLES["BLANK_VALUE"]=" "
STOREFRONT_ENVIRONMENT_VARIABLES["GLOB_VALUE"]="*"
STOREFRONT_ENVIRONMENT_VARIABLES["EMPTY_VALUE"]=""

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
