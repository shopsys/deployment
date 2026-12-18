#!/bin/bash -e
SCENARIO_NAME="cloudflare-excluded-domain"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Production behind Cloudflare with the first domain excluded from the protection:
# - eshop-domain-0 and the MCP ingress (published through the first domain) stay reachable
#   directly on the origin, the MCP ingress keeps its own IP whitelist only,
# - eshop-domain-1, a path-based domain, refuses the requests bypassing Cloudflare.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
export USING_CLOUDFLARE=1
export MCP_IP_WHITELIST="10.0.0.0/8"
CLOUDFLARE_EXCLUDED_DOMAINS=(DOMAIN_HOSTNAME_1)
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

DEPLOY_SIMULATIONS=(continuous-deploy)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
