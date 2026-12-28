#!/bin/bash -e

echo -n "Prepare Domains "

assertVariable "BASE_PATH"
assertVariable "CONFIGURATION_TARGET_PATH"
assertVariable "DOMAINS"
normalize_boolean "RUNNING_PRODUCTION"
assertVariable "RUNNING_PRODUCTION"

# The path is a part of the manifests (the mount of domains_urls.yaml), it has to be relative
CONFIG_DIRECTORY="${CONFIG_DIRECTORY%/}"
if [[ -z "${CONFIG_DIRECTORY}" || "${CONFIG_DIRECTORY}" == /* || "/${CONFIG_DIRECTORY}/" == */../* ]]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] CONFIG_DIRECTORY has to be a directory relative to the application (e.g. app/config), \"${CONFIG_DIRECTORY}\" given"
fi

DOMAINS_URLS_DIST_FILEPATH="$(find_file "${BASE_PATH}/${CONFIG_DIRECTORY}" "domains_urls" 1)"

if [ -z "${DOMAINS_URLS_DIST_FILEPATH}" ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] ${CONFIG_DIRECTORY}/domains_urls.yaml.dist (or .yml.dist) of the application does not exist, set CONFIG_DIRECTORY to the directory of the configuration of the application"
fi

DOMAINS_URLS_FILEPATH="$(remove_dist "${DOMAINS_URLS_DIST_FILEPATH}")"

cp "${DOMAINS_URLS_DIST_FILEPATH}" "${DOMAINS_URLS_FILEPATH}"

if [ -z "${FORCE_HTTP_AUTH_IN_PRODUCTION}" ]; then
  FORCE_HTTP_AUTH_IN_PRODUCTION=()
fi

# Global switch to indicate if site is using Cloudflare (default: disabled)
normalize_boolean "USING_CLOUDFLARE" 0

# Refuses the requests that did not come through a trusted proxy (Cloudflare), added to the
# configuration-snippet of every ingress rendered by render_ingress for a domain behind
# Cloudflare. An ingress of the project that is not rendered by render_ingress and publishes
# other paths of such a domain has to contain it too, see docs/guides/cloudflare.md.
#
# $proxy_protocol_addr_trusted is defined by the nginx.conf template of ingress-nginx (1.13.0
# and newer, with use-proxy-protocol and use-forwarded-headers enabled): it is 1 when the
# address the load balancer passed by the PROXY protocol is in proxy-real-ip-cidr of the
# controller (the Cloudflare ranges and the internal network), 0 otherwise.
#
# The Cloudflare ranges are not put into whitelist-source-range: with the PROXY protocol
# $remote_addr is the address of the visitor, so everybody would get 403. The visitor address
# is neither read from CF-Connecting-IP by a server-snippet, as nginx would then trust the
# header of a request sent directly to the origin - the controller takes it from
# X-Forwarded-For of the requests coming from the trusted addresses.
CLOUDFLARE_ORIGIN_GUARD_SNIPPET='if ($proxy_protocol_addr_trusted = 0) { return 403; }'

# Global switch to disable publishing of the MCP ingress without HTTP basic auth (default: enabled)
normalize_boolean "MCP_INGRESS_ENABLED" 1

# IP ranges allowed to access the MCP ingress, typically VPN egress ranges.
# An empty value keeps the MCP ingress publicly reachable as before.
MCP_IP_WHITELIST=$(echo "${MCP_IP_WHITELIST:-}" | tr -d ' ' | sed 's/,\+/,/g;s/^,//;s/,$//')

# Domains to exclude from the Cloudflare protection (reachable directly on the origin)
if [ -z "${CLOUDFLARE_EXCLUDED_DOMAINS}" ]; then
  CLOUDFLARE_EXCLUDED_DOMAINS=()
fi

##
# Phase 1: Prepare per-domain data
#
# For every domain an associative array DOMAIN_DATA_<index> is created holding all
# the values an ingress template may need:
#   [BASE_DOMAIN]        hostname without path, e.g. "example.com" or "www.example.com"
#   [REDIRECT_DOMAIN]    counterpart hostname the domain redirects from (www/non-www)
#   [URL_PATH]           optional path for path-based domains, e.g. "en" for "example.com/en"
#   [TLS_SECRET_NAME]    TLS secret name, shared by all ingresses of the same hostname
#   [HTTP_AUTH_ENABLED]  1 when the domain is protected by HTTP basic auth
#   [WHITELIST_IPS]      IPs allowed to bypass HTTP basic auth
#   [CLOUDFLARE_ENABLED] 1 when the domain is reachable through Cloudflare only
#
# Ingress manifests rendered in phase 2 read the prepared data (via a nameref, see
# render_ingress) instead of copying configuration from an already generated ingress.
##

# Merge default and environment whitelist IPs: drop whitespace and normalize commas
# (duplicated, leading and trailing commas cover the empty-variable cases)
FINAL_WHITELIST_IPS=$(echo "${DEFAULT_WHITELIST_IPS},${WHITELIST_IPS}" | tr -d ' ' | sed 's/,\+/,/g;s/^,//;s/,$//')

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
    DOMAIN_DATA[TLS_SECRET_NAME]="tls-$(echo "${BASE_DOMAIN}" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9-]/-/g' | sed 's/^-\+\|-\+$//g')"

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
# Phase 2: Render ingress manifests from templates
#
# render_ingress copies the given template, applies the data shared by all ingresses
# of the domain (name, hostname, TLS) and delegates template-specific behavior to the
# given configure function. To publish a new ingress with custom behavior, add
# a template to kubernetes/ingress/, write a configure function and call
# render_ingress below.
##

# render_ingress <template-filename> <target-filename> <ingress-name> <domain-index> [configure-function]
function render_ingress() {
    local TEMPLATE_FILENAME="${1}"
    local TARGET_FILENAME="${2}"
    local INGRESS_NAME="${3}"
    local DOMAIN_INDEX="${4}"
    local CONFIGURE_FUNCTION="${5:-}"
    local -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"
    local TARGET_FILEPATH="${CONFIGURATION_TARGET_PATH}/ingress/${TARGET_FILENAME}"

    cp "${CONFIGURATION_TARGET_PATH}/ingress/${TEMPLATE_FILENAME}" "${TARGET_FILEPATH}"

    yq e -i "
      .metadata.name = \"${INGRESS_NAME}\" |
      .spec.rules[0].host = \"${DOMAIN_DATA[BASE_DOMAIN]}\" |
      .spec.tls[0].hosts += [\"${DOMAIN_DATA[BASE_DOMAIN]}\"] |
      .spec.tls[0].secretName = \"${DOMAIN_DATA[TLS_SECRET_NAME]}\"
    " "${TARGET_FILEPATH}"

    if [ -n "${CONFIGURE_FUNCTION}" ]; then
        ${CONFIGURE_FUNCTION} "${TARGET_FILEPATH}" "${DOMAIN_INDEX}"
    fi

    # Every ingress of a domain behind Cloudflare, whatever its configure function does
    add_cloudflare_origin_guard "${TARGET_FILEPATH}" "${DOMAIN_INDEX}"

    yq e -i ".resources += [\"../../ingress/${TARGET_FILENAME}\"]" "${CONFIGURATION_TARGET_PATH}/kustomize/webserver/kustomization.yaml"
}

# add_cloudflare_origin_guard <ingress-filepath> <domain-index>
# Makes the ingress refuse the requests that bypass Cloudflare when the domain is behind it:
# CLOUDFLARE_ORIGIN_GUARD_SNIPPET is put at the beginning of the configuration-snippet, so that
# neither a redirect nor the HTTP auth answers such a request. render_ingress calls it for
# every ingress it renders.
function add_cloudflare_origin_guard() {
    local TARGET_FILEPATH="${1}"

    if [ -z "${2}" ] || ! declare -p "DOMAIN_DATA_${2}" &> /dev/null; then
        configuration_error "[${RED}ERROR${NO_COLOR}] add_cloudflare_origin_guard: \"${2}\" is not an index of a domain in DOMAINS"
    fi

    local -n GUARDED_DOMAIN_DATA="DOMAIN_DATA_${2}"

    if [ "${GUARDED_DOMAIN_DATA[CLOUDFLARE_ENABLED]}" != "1" ]; then
        return 0
    fi

    GUARD="${CLOUDFLARE_ORIGIN_GUARD_SNIPPET}" yq e -i '
      .metadata.annotations."nginx.ingress.kubernetes.io/configuration-snippet" |= ([strenv(GUARD), .] | map(select(. != null and . != "")) | join(" "))
    ' "${TARGET_FILEPATH}"
}

# Main application ingress: serves the whole domain, redirects between the www and
# non-www variant and is protected by HTTP basic auth with IP whitelisting outside
# production (or when forced by FORCE_HTTP_AUTH_IN_PRODUCTION). A domain behind Cloudflare
# refuses the requests sent directly to the origin (CLOUDFLARE_ORIGIN_GUARD_SNIPPET).
function configure_default_ingress() {
    local TARGET_FILEPATH="${1}"
    local DOMAIN_INDEX="${2}"
    local -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"

    # Redirect http to https and redirect between the www and non-www variant of the domain
    local CONFIGURATION_SNIPPET='if ($scheme = http) { return 308 https://$host$request_uri; } '
    if [[ ${DOMAIN_DATA[BASE_DOMAIN]} == "www."* ]]; then
        CONFIGURATION_SNIPPET+='if ($host ~ ^(?!www\.)(?<domain>.+)$) { return 308 https://www.$domain$request_uri; }'
    else
        CONFIGURATION_SNIPPET+='if ($host ~ ^www\.(?<domain>.+)$) { return 308 https://$domain$request_uri; }'
    fi

    CONFIGURATION_SNIPPET="${CONFIGURATION_SNIPPET}" yq e -i '
      .metadata.annotations."nginx.ingress.kubernetes.io/configuration-snippet" = strenv(CONFIGURATION_SNIPPET)
    ' "${TARGET_FILEPATH}"

    yq e -i "
      .spec.rules += [{\"host\": \"${DOMAIN_DATA[REDIRECT_DOMAIN]}\"}] |
      .spec.tls[0].hosts += [\"${DOMAIN_DATA[REDIRECT_DOMAIN]}\"]
    " "${TARGET_FILEPATH}"

    if [ -n "${DOMAIN_DATA[URL_PATH]}" ]; then
        yq e -i ".spec.rules[0].http.paths[0].path = \"/${DOMAIN_DATA[URL_PATH]}\"" "${TARGET_FILEPATH}"
    fi

    if [ "${DOMAIN_DATA[HTTP_AUTH_ENABLED]}" = "1" ]; then
        yq e -i '
          .metadata.annotations."nginx.ingress.kubernetes.io/auth-type" = "basic" |
          .metadata.annotations."nginx.ingress.kubernetes.io/auth-secret" = "http-auth" |
          .metadata.annotations."nginx.ingress.kubernetes.io/auth-realm" = "Authentication Required - ok"
        ' "${TARGET_FILEPATH}"

        # Apply the whitelist allowing to bypass the HTTP basic auth if we have any IPs
        if [ -n "${DOMAIN_DATA[WHITELIST_IPS]}" ]; then
            WHITELIST_IPS="${DOMAIN_DATA[WHITELIST_IPS]}" yq e -i '
              .metadata.annotations."nginx.ingress.kubernetes.io/whitelist-source-range" = strenv(WHITELIST_IPS) |
              .metadata.annotations."nginx.ingress.kubernetes.io/satisfy" = "any"
            ' "${TARGET_FILEPATH}"
        fi
    fi
}

for (( DOMAIN_INDEX=0; DOMAIN_INDEX<DOMAIN_COUNT; DOMAIN_INDEX++ )); do
    render_ingress ".ingress.yaml" "ingress-${DOMAIN_INDEX}.yaml" "eshop-domain-${DOMAIN_INDEX}" "${DOMAIN_INDEX}" configure_default_ingress
done

# MCP ingress: publishes the MCP paths (defined in the .ingress-mcp.yaml template)
# without HTTP basic auth so external MCP clients (e.g. Claude Code) stay reachable.
# Basic auth and the MCP Bearer token both use the single Authorization header, so
# while basic auth is enabled on the main ingress the Bearer token never reaches the
# application. The published paths are protected by the application itself (Bearer
# token on /_mcp) or are public by the OAuth specification.
#
# The MCP server is published only through the first domain, always on root-level
# paths (a path-based first domain does not shift them), and the ingress is rendered
# regardless of HTTP basic auth so the MCP paths are always served separately from
# the main ingress and the routing does not differ between environments.
#
# The ingress intentionally does not repeat any main ingress configuration:
# - the TLS certificate is reused via the shared TLS secret (no cert-manager
#   annotation, so no duplicate Certificate is issued),
#
# The refusal of the requests bypassing Cloudflare (CLOUDFLARE_ORIGIN_GUARD_SNIPPET) is
# location-scoped, render_ingress adds it to this ingress as to any other.
function configure_mcp_ingress() {
    local TARGET_FILEPATH="${1}"

    if [ -n "${MCP_IP_WHITELIST}" ]; then
        MCP_IP_WHITELIST="${MCP_IP_WHITELIST}" yq e -i '
          .metadata.annotations."nginx.ingress.kubernetes.io/whitelist-source-range" = strenv(MCP_IP_WHITELIST)
        ' "${TARGET_FILEPATH}"
    fi
}

if [ "${MCP_INGRESS_ENABLED}" = "1" ]; then
    render_ingress ".ingress-mcp.yaml" "ingress-mcp.yaml" "eshop-mcp" 0 configure_mcp_ingress
fi

echo -e "[${GREEN}OK${NO_COLOR}]"
