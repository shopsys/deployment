#!/bin/bash -e
SCENARIO_NAME="gateway-production"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Production published via Gateway API. The first domain is behind Cloudflare and is not
# launched yet: it accepts requests from Cloudflare only (including its MCP route, where
# MCP_IP_WHITELIST cannot be applied) and its HTTP basic auth cannot be bypassed by the
# whitelisted IPs. The second domain is public and reachable directly. Two additional
# domains are redirected to the second domain.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
export GATEWAY_API_ENABLED=1
export MCP_IP_WHITELIST="203.0.113.0/24,198.51.100.10/32"
export USING_CLOUDFLARE=1
export CLOUDFLARE_IPS="103.21.244.0/22, 104.16.0.0/13, 2400:cb00::/32"
CLOUDFLARE_EXCLUDED_DOMAINS=(DOMAIN_HOSTNAME_2)
FORCE_HTTP_AUTH_IN_PRODUCTION=(DOMAIN_HOSTNAME_1)
export WHITELIST_IPS="10.0.0.0/8"
declare -A REDIRECT_DOMAINS=(
    [DOMAIN_HOSTNAME_2]="shop.at, www.shop.at"
)
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
    ["feed-generator"]='0 */2 * * *'
)

DEFAULT_CONSUMERS=(
    "email:email_transport:2"
    "order:order_transport:3"
)

case "$1" in
    "generate") run_merge; run_generate ;;
    *) echo "Usage: $0 generate"; exit 1 ;;
esac
