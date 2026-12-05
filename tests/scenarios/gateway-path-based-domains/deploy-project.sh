#!/bin/bash -e
SCENARIO_NAME="gateway-path-based-domains"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Two domains sharing a single hostname (the second one is path-based): the hostname must
# be published only once (Certificate, HTTPS listeners, redirect routes), while every domain
# gets its own route. The second domain is not launched yet, so it is the only one
# protected by HTTP basic auth. The project attaches to a non-default Gateway and
# does not publish the MCP route.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
export GATEWAY_API_ENABLED=1
export MCP_INGRESS_ENABLED=0
FORCE_HTTP_AUTH_IN_PRODUCTION=(DOMAIN_HOSTNAME_2)
export GATEWAY_NAME="cloudflare"
export GATEWAY_NAMESPACE="gateway-system"
export GATEWAY_HTTP_LISTENER_NAME="web"
export RABBITMQ_DOMAIN_HOSTNAME="rabbitmq.example.com"
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

case "$1" in
    "generate") run_merge; run_generate ;;
    *) echo "Usage: $0 generate"; exit 1 ;;
esac
