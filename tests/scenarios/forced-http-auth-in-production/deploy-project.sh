#!/bin/bash -e
SCENARIO_NAME="forced-http-auth-in-production"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The second domain is not launched yet, it stays behind HTTP auth in production
# (FORCE_HTTP_AUTH_IN_PRODUCTION): the secret of the HTTP auth is created in production as well
# and the website check of the domain authenticates by HTTP_AUTH_CREDENTIALS.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
HTTP_AUTH_CREDENTIALS="tester:secret"

FORCE_HTTP_AUTH_IN_PRODUCTION=(
    DOMAIN_HOSTNAME_2
)

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
