#!/bin/bash -e

# Sourced by domains.sh when the domains are published by Ingress resources (default)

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

    yq e -i ".resources += [\"../../ingress/${TARGET_FILENAME}\"]" "${CONFIGURATION_TARGET_PATH}/kustomize/webserver/kustomization.yaml"
}

# Main application ingress: serves the whole domain, redirects between the www and
# non-www variant and is protected by HTTP basic auth with IP whitelisting outside
# production (or when forced by FORCE_HTTP_AUTH_IN_PRODUCTION).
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

    if [ "${DOMAIN_DATA[CLOUDFLARE_ENABLED]}" = "1" ]; then
        yq e -i '.metadata.annotations."nginx.ingress.kubernetes.io/server-snippet" = "real_ip_header CF-Connecting-IP;"' "${TARGET_FILEPATH}"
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
# - server-scoped nginx settings of the main ingress (e.g. the Cloudflare
#   real_ip_header server-snippet) apply to the MCP locations automatically, because
#   ingress-nginx merges all ingresses of the same hostname into a single server block.
function configure_mcp_ingress() {
    local TARGET_FILEPATH="${1}"

    if [ -n "${MCP_IP_WHITELIST}" ]; then
        MCP_IP_WHITELIST="${MCP_IP_WHITELIST}" yq e -i '
          .metadata.annotations."nginx.ingress.kubernetes.io/whitelist-source-range" = strenv(MCP_IP_WHITELIST)
        ' "${TARGET_FILEPATH}"
    fi
}

if declare -p REDIRECT_DOMAINS > /dev/null 2>&1 && [ -n "$(normalize_list "${REDIRECT_DOMAINS[*]}")" ]; then
    DOMAINS_WARNINGS+=("REDIRECT_DOMAINS are supported only with Gateway API (GATEWAY_API_ENABLED=1), the domains are not redirected")
fi

if [ "${MCP_INGRESS_ENABLED}" = "1" ]; then
    render_ingress ".ingress-mcp.yaml" "ingress-mcp.yaml" "eshop-mcp" 0 configure_mcp_ingress
fi
