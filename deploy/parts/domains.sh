#!/bin/bash -e

echo -n "Prepare Domains "

assertVariable "BASE_PATH"
assertVariable "CONFIGURATION_TARGET_PATH"
assertVariable "DOMAINS"
assertVariable "RUNNING_PRODUCTION"

DOMAINS_URLS_DIST_FILEPATH="$(find_file "${BASE_PATH}/config" "domains_urls" 1)"
DOMAINS_URLS_FILEPATH="$(remove_dist "${DOMAINS_URLS_DIST_FILEPATH}")"

cp "${DOMAINS_URLS_DIST_FILEPATH}" "${DOMAINS_URLS_FILEPATH}"

if [ -z "${FORCE_HTTP_AUTH_IN_PRODUCTION}" ]; then
  FORCE_HTTP_AUTH_IN_PRODUCTION=()
fi

# Global switch to indicate if site is using Cloudflare (default: disabled)
USING_CLOUDFLARE=${USING_CLOUDFLARE:-0}

# Global switch to disable publishing of the MCP ingress without HTTP basic auth (default: enabled)
MCP_INGRESS_ENABLED=${MCP_INGRESS_ENABLED:-1}

# IP ranges allowed to access the MCP ingress, typically VPN egress ranges.
# An empty value keeps the MCP ingress publicly reachable as before.
MCP_IP_WHITELIST=$(normalize_list "${MCP_IP_WHITELIST:-}")

# Domains to exclude from Cloudflare IP whitelisting
if [ -z "${CLOUDFLARE_EXCLUDED_DOMAINS}" ]; then
  CLOUDFLARE_EXCLUDED_DOMAINS=()
fi

# Warnings printed once the domains are prepared
DOMAINS_WARNINGS=()

##
# Phase 1: Prepare per-domain data
#
# For every domain an associative array DOMAIN_DATA_<index> is created holding all
# the values a template may need:
#   [BASE_DOMAIN]        hostname without path, e.g. "example.com" or "www.example.com"
#   [REDIRECT_DOMAIN]    counterpart hostname the domain redirects from (www/non-www)
#   [URL_PATH]           optional path for path-based domains, e.g. "en" for "example.com/en"
#   [TLS_SECRET_NAME]    TLS secret name, shared by all ingresses of the same hostname
#   [HTTP_AUTH_ENABLED]  1 when the domain is protected by HTTP basic auth
#   [WHITELIST_IPS]      IPs allowed to bypass HTTP basic auth
#   [CLOUDFLARE_ENABLED] 1 when the domain is routed through Cloudflare
#
# Manifests rendered in phase 2 read the prepared data (via a nameref) instead of
# copying configuration from an already generated manifest.
##

# Merge default and environment whitelist IPs: drop whitespace and normalize commas
# (duplicated, leading and trailing commas cover the empty-variable cases)
FINAL_WHITELIST_IPS=$(normalize_list "${DEFAULT_WHITELIST_IPS},${WHITELIST_IPS}")

# prepare_domain_data <domain-variable-name> <domain-index>
function prepare_domain_data() {
    local DOMAIN="${1}"
    local DOMAIN_INDEX="${2}"

    declare -g -A "DOMAIN_DATA_${DOMAIN_INDEX}"
    local -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"

    local BASE_DOMAIN=${!DOMAIN}
    local URL_PATH=""

    if [[ "${BASE_DOMAIN}" == *"/"* ]]; then
        URL_PATH=${BASE_DOMAIN##*\/}
        BASE_DOMAIN=${BASE_DOMAIN%%\/*} # Remove path from Domain if exists
    fi

    DOMAIN_DATA[BASE_DOMAIN]="${BASE_DOMAIN}"
    DOMAIN_DATA[URL_PATH]="${URL_PATH}"

    if [[ ${BASE_DOMAIN} == "www."* ]]; then
        DOMAIN_DATA[REDIRECT_DOMAIN]=${BASE_DOMAIN#"www."}
    else
        DOMAIN_DATA[REDIRECT_DOMAIN]="www.${BASE_DOMAIN}"
    fi

    # Generate TLS secret name from BASE_DOMAIN to ensure domains with same host share the same certificate
    # Sanitize to meet Kubernetes naming requirements: lowercase alphanumeric and hyphens only, no leading/trailing hyphens
    DOMAIN_DATA[TLS_SECRET_NAME]="tls-$(sanitize_resource_name "${BASE_DOMAIN}")"

    DOMAIN_DATA[HTTP_AUTH_ENABLED]=0
    if [ "${RUNNING_PRODUCTION}" -ne "1" ] || containsElement "${DOMAIN}" "${FORCE_HTTP_AUTH_IN_PRODUCTION[@]}"; then
        DOMAIN_DATA[HTTP_AUTH_ENABLED]=1
    fi

    DOMAIN_DATA[WHITELIST_IPS]="${FINAL_WHITELIST_IPS}"

    DOMAIN_DATA[CLOUDFLARE_ENABLED]=0
    if [ "${USING_CLOUDFLARE}" = "1" ] && ! containsElement "${DOMAIN}" "${CLOUDFLARE_EXCLUDED_DOMAINS[@]}"; then
        DOMAIN_DATA[CLOUDFLARE_ENABLED]=1
    fi

    yq e -i ".domains_urls[${DOMAIN_INDEX}].url=\"https://${BASE_DOMAIN}${URL_PATH:+/${URL_PATH}}\"" "${DOMAINS_URLS_FILEPATH}"
}

DOMAINS=(${DOMAINS[@]}) # Normalize to an array even when provided as a space-separated string
DOMAIN_COUNT=${#DOMAINS[@]}

for DOMAIN_INDEX in "${!DOMAINS[@]}"; do
    prepare_domain_data "${DOMAINS[${DOMAIN_INDEX}]}" "${DOMAIN_INDEX}"
done

##
# Phase 2: Render the manifests publishing the domains
#
# The domains are published by Ingress resources (ingress-nginx) by default, or via
# Gateway API (NGINX Gateway Fabric) when GATEWAY_API_ENABLED=1. Ingress is going to be
# removed once all the projects are switched to Gateway API.
##

if [ "${GATEWAY_API_ENABLED}" = "1" ]; then
    source "$(dirname "${BASH_SOURCE[0]}")/domains-gateway.sh"
else
    source "$(dirname "${BASH_SOURCE[0]}")/domains-ingress.sh"
fi

echo -e "[${GREEN}OK${NO_COLOR}]"

for DOMAINS_WARNING in "${DOMAINS_WARNINGS[@]}"; do
    echo -e "[${YELLOW}WARNING${NO_COLOR}] ${DOMAINS_WARNING}"
done
