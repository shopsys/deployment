#!/bin/bash -e
SCENARIO_NAME="gateway-development"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Development environment published via Gateway API. Being non-production, HTTP basic auth (with the IP whitelist
# allowed to bypass it) is enabled automatically. This covers the basic auth + MCP case:
# the MCP route must stay free of the basic auth filters so external Bearer-token MCP
# clients stay reachable.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=0
export GATEWAY_API_ENABLED=1
# line breaks are accepted as separators (a list pasted into a CI/CD variable)
export MCP_IP_WHITELIST=$'203.0.113.0/24\n198.51.100.10'
export WHITELIST_IPS="10.0.0.0/8,192.168.0.0/16"
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "generate") run_merge; run_generate ;;
    *) echo "Usage: $0 generate"; exit 1 ;;
esac
