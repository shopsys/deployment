#!/bin/bash -e

# Sourced by domains.sh when the domains are published via Gateway API (GATEWAY_API_ENABLED=1)

# The addresses end up in the NGINX configuration of the shared Gateway
assert_ip_list "WHITELIST_IPS" "${FINAL_WHITELIST_IPS}"
assert_ip_list "MCP_IP_WHITELIST" "${MCP_IP_WHITELIST}"

# Domains behind Cloudflare (USING_CLOUDFLARE) are reachable through Cloudflare only.
# The Gateway sees the Cloudflare addresses instead of the client ones there, so the
# client IP whitelists cannot be applied to them and have to be set up in Cloudflare.
#
# The allowed ranges are CLOUDFLARE_IPS if set, otherwise the current ranges downloaded
# from Cloudflare (so a new range does not have to wait for a new version of the
# deployment), with the bundled ranges (https://www.cloudflare.com/ips/) as a fallback.
if [ "${USING_CLOUDFLARE}" = "1" ] && [ -z "${CLOUDFLARE_IPS}" ] && ! CLOUDFLARE_IPS=$(fetch_cloudflare_ips); then
    CLOUDFLARE_IPS="103.21.244.0/22,103.22.200.0/22,103.31.4.0/22,104.16.0.0/13,104.24.0.0/14,108.162.192.0/18,131.0.72.0/22,141.101.64.0/18,162.158.0.0/15,172.64.0.0/13,173.245.48.0/20,188.114.96.0/20,190.93.240.0/20,197.234.240.0/22,198.41.128.0/17,2400:cb00::/32,2606:4700::/32,2803:f800::/32,2405:b500::/32,2405:8100::/32,2a06:98c0::/29,2c0f:f248::/32"
    DOMAINS_WARNINGS+=("Current Cloudflare IP ranges could not be downloaded, the ranges bundled with the deployment are used. If they are outdated, a part of the traffic from Cloudflare is refused.")
fi

CLOUDFLARE_IPS=$(normalize_list "${CLOUDFLARE_IPS}")
assert_ip_list "CLOUDFLARE_IPS" "${CLOUDFLARE_IPS}"

if [ "${USING_CLOUDFLARE}" = "1" ] && [ -z "${CLOUDFLARE_IPS}" ]; then
    echo -e "[${RED}ERROR${NO_COLOR}] CLOUDFLARE_IPS does not contain any IP range"
    exit 1
fi

##
# Render Gateway API manifests
#
# Every hostname is published once (Certificate, HTTPS listeners and the redirect routes,
# see gateway_publish_hostname in functions.sh) and every domain gets its own route
# rendered from a template in kubernetes/gateway/.
##

# Manifests added by the project to orchestration/kubernetes/gateway/ (custom routes,
# filters, policies) are deployed as they are. Besides the placeholders replaced in every
# manifest (kubernetes-variables.sh) they may use the placeholders of the shared Gateway
# and {{DOMAIN_HOSTNAME_<n>}} standing for the hostname of a domain.
for PROJECT_MANIFEST_FILEPATH in "${CONFIGURATION_TARGET_PATH}"/gateway/*.yaml "${CONFIGURATION_TARGET_PATH}"/gateway/*.yml; do
    if [ ! -f "${PROJECT_MANIFEST_FILEPATH}" ]; then
        continue
    fi

    DOMAIN_PLACEHOLDERS=()
    for DOMAIN_INDEX in "${!DOMAINS[@]}"; do
        declare -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"
        DOMAIN_PLACEHOLDERS+=("${DOMAINS[${DOMAIN_INDEX}]}=${DOMAIN_DATA[BASE_DOMAIN]}")
        unset -n DOMAIN_DATA
    done

    gateway_replace_placeholders "$(basename "${PROJECT_MANIFEST_FILEPATH}")" "${DOMAIN_PLACEHOLDERS[@]}"
    gateway_register_manifest "$(basename "${PROJECT_MANIFEST_FILEPATH}")"
done

# Names of the filters defined by .authentication-filter.yaml
# and .snippets-filter-http-auth-whitelist.yaml
HTTP_AUTH_FILTER_NAME="http-auth"
HTTP_AUTH_WHITELIST_FILTER_NAME="http-auth-whitelist"

# Renders the HTTP basic auth filter (once, it is shared by all the routes)
function render_http_auth_filter() {
    if [ ! -f "${CONFIGURATION_TARGET_PATH}/gateway/authentication-filter.yaml" ]; then
        gateway_render_template ".authentication-filter.yaml" "authentication-filter.yaml"
    fi
}

# Renders the snippet allowing the whitelisted IPs to bypass the HTTP basic auth
# (once, it is shared by all the routes)
function render_http_auth_whitelist_filter() {
    if [ -f "${CONFIGURATION_TARGET_PATH}/gateway/snippets-filter-http-auth-whitelist.yaml" ]; then
        return
    fi

    gateway_render_template ".snippets-filter-http-auth-whitelist.yaml" "snippets-filter-http-auth-whitelist.yaml"

    SNIPPET="satisfy any;"$'\n'"allow ${FINAL_WHITELIST_IPS//,/;$'\n'allow };"$'\n'"deny all;" \
        yq e -i '.spec.snippets[0].value = strenv(SNIPPET)' "${CONFIGURATION_TARGET_PATH}/gateway/snippets-filter-http-auth-whitelist.yaml"
}

# Main application route: serves the whole domain (or its path for path-based domains)
# and is protected by HTTP basic auth with IP whitelisting outside production (or when
# forced by FORCE_HTTP_AUTH_IN_PRODUCTION). A domain behind Cloudflare accepts requests
# from the Cloudflare network only and its HTTP basic auth cannot be bypassed.
# Plain HTTP and the www/non-www counterpart of the hostname are redirected by the
# redirect routes of the hostname.
function render_domain_route() {
    local DOMAIN_INDEX="${1}"
    local -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"

    gateway_publish_hostname "${DOMAIN_DATA[BASE_DOMAIN]}" "${DOMAIN_DATA[REDIRECT_DOMAIN]}"

    local ALLOWED_IPS=""
    if [ "${DOMAIN_DATA[CLOUDFLARE_ENABLED]}" = "1" ]; then
        ALLOWED_IPS="${CLOUDFLARE_IPS}"
    fi

    gateway_render_route ".http-route.yaml" "eshop-domain-${DOMAIN_INDEX}" "${ALLOWED_IPS}" \
        "HOSTNAME=${DOMAIN_DATA[BASE_DOMAIN]}" "URL_PATH=${DOMAIN_DATA[URL_PATH]}"

    if [ "${DOMAIN_DATA[HTTP_AUTH_ENABLED]}" = "1" ]; then
        render_http_auth_filter
        gateway_add_route_filter "http-route-eshop-domain-${DOMAIN_INDEX}.yaml" "AuthenticationFilter" "${HTTP_AUTH_FILTER_NAME}"

        if [ -n "${FINAL_WHITELIST_IPS}" ] && [ "${DOMAIN_DATA[CLOUDFLARE_ENABLED]}" != "1" ]; then
            render_http_auth_whitelist_filter
            gateway_add_route_filter "http-route-eshop-domain-${DOMAIN_INDEX}.yaml" "SnippetsFilter" "${HTTP_AUTH_WHITELIST_FILTER_NAME}"
        fi
    fi
}

for (( DOMAIN_INDEX=0; DOMAIN_INDEX<DOMAIN_COUNT; DOMAIN_INDEX++ )); do
    render_domain_route "${DOMAIN_INDEX}"
done

# Additional domains redirected to a domain of the project (REDIRECT_DOMAINS), e.g. former
# or alternative domains of the e-shop. Every listed hostname gets its own certificate and
# HTTPS listener and is redirected the same way as the www/non-www counterpart of a domain:
# http://old.example -> https://old.example -> https://<domain>, keeping the path.
# The redirect does not carry the HSTS header - its includeSubDomains would be forced on
# a domain the e-shop does not run on.
if declare -p REDIRECT_DOMAINS > /dev/null 2>&1; then
    if [[ "$(declare -p REDIRECT_DOMAINS)" != "declare -A"* ]]; then
        echo -e "[${RED}ERROR${NO_COLOR}] REDIRECT_DOMAINS has to be an associative array (declare -A REDIRECT_DOMAINS=(...))"
        exit 1
    fi

    for REDIRECT_DOMAINS_TARGET in "${!REDIRECT_DOMAINS[@]}"; do
        if ! containsElement "${REDIRECT_DOMAINS_TARGET}" "${DOMAINS[@]}"; then
            echo -e "[${RED}ERROR${NO_COLOR}] REDIRECT_DOMAINS refers to \"${REDIRECT_DOMAINS_TARGET}\", which is not listed in DOMAINS"
            exit 1
        fi
    done

    for (( DOMAIN_INDEX=0; DOMAIN_INDEX<DOMAIN_COUNT; DOMAIN_INDEX++ )); do
        declare -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"

        IFS=',' read -r -a REDIRECT_HOSTNAMES <<< "$(normalize_list "${REDIRECT_DOMAINS[${DOMAINS[${DOMAIN_INDEX}]}]:-}")"

        for REDIRECT_HOSTNAME in "${REDIRECT_HOSTNAMES[@]}"; do
            assert_hostname "REDIRECT_DOMAINS" "${REDIRECT_HOSTNAME}"

            if [ -n "${GATEWAY_PUBLISHED_HOSTNAMES[${REDIRECT_HOSTNAME}]:-}" ]; then
                echo -e "[${RED}ERROR${NO_COLOR}] REDIRECT_DOMAINS contains \"${REDIRECT_HOSTNAME}\", which is already used by the project"
                exit 1
            fi

            gateway_publish_hostname "${REDIRECT_HOSTNAME}"
            gateway_redirect_hostname "${REDIRECT_HOSTNAME}" "${DOMAIN_DATA[BASE_DOMAIN]}"
        done

        unset -n DOMAIN_DATA
    done
fi

# MCP route: publishes the MCP paths (defined in the .http-route-mcp.yaml template)
# without HTTP basic auth so external MCP clients (e.g. Claude Code) stay reachable.
#
# MCP_INGRESS_ENABLED and MCP_IP_WHITELIST behave the same as for the MCP ingress, except
# for a first domain behind Cloudflare: the route accepts requests from the Cloudflare
# network only and MCP_IP_WHITELIST has to be set up in Cloudflare.
# The MCP server is published only through the first domain, always on root-level
# paths (a path-based first domain does not shift them), and the route is rendered
# regardless of HTTP basic auth so the routing does not differ between environments.
if [ "${MCP_INGRESS_ENABLED}" = "1" ]; then
    MCP_ALLOWED_IPS="${MCP_IP_WHITELIST}"
    if [ "${DOMAIN_DATA_0[CLOUDFLARE_ENABLED]}" = "1" ]; then
        MCP_ALLOWED_IPS="${CLOUDFLARE_IPS}"
    fi

    gateway_render_route ".http-route-mcp.yaml" "eshop-mcp" "${MCP_ALLOWED_IPS}" "HOSTNAME=${DOMAIN_DATA_0[BASE_DOMAIN]}"
fi

# Client IP whitelists that could not be applied because of Cloudflare
GATEWAY_CLOUDFLARE_IGNORED_WHITELISTS=()

for (( DOMAIN_INDEX=0; DOMAIN_INDEX<DOMAIN_COUNT; DOMAIN_INDEX++ )); do
    declare -n DOMAIN_DATA="DOMAIN_DATA_${DOMAIN_INDEX}"

    if [ "${DOMAIN_DATA[CLOUDFLARE_ENABLED]}" = "1" ] && [ "${DOMAIN_DATA[HTTP_AUTH_ENABLED]}" = "1" ] && [ -n "${FINAL_WHITELIST_IPS}" ]; then
        GATEWAY_CLOUDFLARE_IGNORED_WHITELISTS+=("WHITELIST_IPS (${DOMAIN_DATA[BASE_DOMAIN]})")
    fi

    unset -n DOMAIN_DATA
done

if [ "${MCP_INGRESS_ENABLED}" = "1" ] && [ "${DOMAIN_DATA_0[CLOUDFLARE_ENABLED]}" = "1" ] && [ -n "${MCP_IP_WHITELIST}" ]; then
    GATEWAY_CLOUDFLARE_IGNORED_WHITELISTS+=("MCP_IP_WHITELIST (${DOMAIN_DATA_0[BASE_DOMAIN]})")
fi

if [ "${#GATEWAY_CLOUDFLARE_IGNORED_WHITELISTS[@]}" -gt 0 ]; then
    DOMAINS_WARNINGS+=("Domains behind Cloudflare accept requests from Cloudflare only, set up these client IP whitelists in Cloudflare instead (see README.md):$(printf '\n    %s' "${GATEWAY_CLOUDFLARE_IGNORED_WHITELISTS[@]}")")
fi
