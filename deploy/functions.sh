#!/bin/bash -e

RED='\e[31m'
GREEN='\e[32m'
YELLOW='\e[33m'
NO_COLOR='\e[39m'

function assertVariable() {
    var="$1"
    if [ -n "${!var}" ]; then
        return
    else
        echo "Variable $1 is not set"
        return 2
    fi
}

function containsElement () {
    local e match="$1"
    shift
    for e; do
        [[ "$e" == "$match" ]] && return 0
    done
    return 1
}

function slack_notification() {
    if [ -n "${SLACK_CHANNEL}" ]; then
        python ${DEPLOY_TARGET_PATH}/slack-notification.py "$1"
    fi
}

function runCommand() {
    if LAST_COMMAND_OUTPUT=$(eval "${2} 2>&1" 2>&1)
    then
        echo -e "[${GREEN}OK${NO_COLOR}]"
    else
        if [ $1 == "ERROR" ]; then
            echo -e "[${RED}ERROR${NO_COLOR}]"
            echo ""
            echo "${LAST_COMMAND_OUTPUT}"
            slack_notification "error"
            exit 1
        else
            echo -e "[${YELLOW}${1}${NO_COLOR}]"
        fi
    fi
}

function merge_configuration() {
    BASE_SCRIPT_PATH="${BASE_PATH}/vendor/shopsys/deployment/kubernetes"
    BASE_DEPLOYMENT_PATH="${BASE_PATH}/vendor/shopsys/deployment/deploy"
    OVERRIDEN_SCRIPT_PATH="${BASE_PATH}/orchestration/kubernetes"

    rm -rf "${CONFIGURATION_TARGET_PATH}"
    mkdir -p "${CONFIGURATION_TARGET_PATH}"

    cp -R "${BASE_SCRIPT_PATH}/." "${CONFIGURATION_TARGET_PATH}/"
    if [[ -d "${OVERRIDEN_SCRIPT_PATH}" ]]; then
        cp -R "${OVERRIDEN_SCRIPT_PATH}/." "${CONFIGURATION_TARGET_PATH}/"
    fi

    rm -rf "${DEPLOY_TARGET_PATH}"
    mkdir -p "${DEPLOY_TARGET_PATH}"

    cp -R "${BASE_DEPLOYMENT_PATH}/." "${DEPLOY_TARGET_PATH}/"
}

function find_file() {
    path=${1}
    filename=${2}
    is_dist=${3:-0}

    if [ ${is_dist} -eq 1 ];
    then
        echo "$(find "${path}" -type f -name "${filename}.yml.dist" -o -name "${filename}.yaml.dist")"
    else
        echo "$(find "${path}" -type f -name "${filename}.yml" -o -name "${filename}.yaml")"
    fi
}

function remove_dist() {
    echo ${1%.*}
}

function create_consumer_manifests() {
    local -a DEFAULT_CONSUMERS=("$@")

    TEMPLATE_PATH="${CONFIGURATION_TARGET_PATH}/manifest-templates/consumer.template.yaml"

    for CONSUMER in "${DEFAULT_CONSUMERS[@]}"; do
        IFS=":" read -r NAME TRANSPORT_NAMES REPLICAS_COUNT <<< "$CONSUMER"

        CONSUMER_MANIFEST_PATH="${CONFIGURATION_TARGET_PATH}/deployments/consumer-${NAME}.yaml"

        cp "${TEMPLATE_PATH}" "${CONSUMER_MANIFEST_PATH}"

        sed -i "s|{{NAME}}|${NAME}|g" "${CONSUMER_MANIFEST_PATH}"
        sed -i "s|{{TRANSPORT_NAMES}}|${TRANSPORT_NAMES}|g" "${CONSUMER_MANIFEST_PATH}"
        sed -i "s|{{REPLICAS_COUNT}}|${REPLICAS_COUNT}|g" "${CONSUMER_MANIFEST_PATH}"

        sed -i "/resources:/a\    - ../../../deployments/consumer-${NAME}.yaml" "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/continuous-deploy/kustomization.yaml"
        sed -i "/resources:/a\    - ../../../deployments/consumer-${NAME}.yaml" "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/first-deploy/kustomization.yaml"
        sed -i "/resources:/a\    - ../../../deployments/consumer-${NAME}.yaml" "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/first-deploy-with-demo-data/kustomization.yaml"
    done
}

##
# Gateway API (used when GATEWAY_API_ENABLED=1)
#
# The application is published through a shared cluster Gateway managed by the cluster
# administrator (NGINX Gateway Fabric). The project owns only namespaced resources:
# a ListenerSet with its HTTPS listeners, Certificates, HTTPRoutes and policies.
# Manifests are rendered from the dot-prefixed templates in kubernetes/gateway/ by
# replacing their {{KEY}} placeholders; yq is used only to fill in lists.
##

# Publish the project via Gateway API instead of Ingress resources (default: disabled)
GATEWAY_API_ENABLED=${GATEWAY_API_ENABLED:-0}

# Shared Gateway the project attaches to and the name of its plain HTTP listener
GATEWAY_NAME=${GATEWAY_NAME:-main}
GATEWAY_NAMESPACE=${GATEWAY_NAMESPACE:-nginx-gateway}
GATEWAY_HTTP_LISTENER_NAME=${GATEWAY_HTTP_LISTENER_NAME:-http}

# Label of the manifests rendered by the deployment, resources carrying it that are no
# longer rendered are deleted from the namespace of the project (see deploy/parts/deploy.sh)
GATEWAY_MANAGED_BY_LABEL="app.kubernetes.io/managed-by"
GATEWAY_MANAGED_BY_VALUE="shopsys-deployment"

# Limits given by the Gateway API / NGINX Gateway Fabric resources
GATEWAY_MAX_LISTENERS=64
GATEWAY_MAX_ACCESS_POLICY_RULES=64

# Hostnames already published by gateway_publish_hostname
declare -g -A GATEWAY_PUBLISHED_HOSTNAMES=()

# Hostnames by the resource name suffix derived from them (see gateway_claim_name_suffix)
declare -g -A GATEWAY_NAME_SUFFIXES=()

GATEWAY_LISTENERS_COUNT=0

# The gateway_* functions do nothing unless the project is published via Gateway API, so
# a deploy-project.sh calling them works with Ingress as well.
function gateway_api_enabled() {
    [ "${GATEWAY_API_ENABLED}" = "1" ]
}

# gateway_claim_name_suffix <hostname>
# Resource and file names are derived from the sanitized hostname. Different hostnames may
# be sanitized to the same name (www.shop.com and www-shop.com), which would silently
# overwrite the manifests of the first one.
function gateway_claim_name_suffix() {
    local NAME_SUFFIX
    NAME_SUFFIX="$(sanitize_resource_name "${1}")"

    if [ "${GATEWAY_NAME_SUFFIXES[${NAME_SUFFIX}]:-${1}}" != "${1}" ]; then
        echo -e "[${RED}ERROR${NO_COLOR}] Hostnames \"${GATEWAY_NAME_SUFFIXES[${NAME_SUFFIX}]}\" and \"${1}\" cannot be published together, both would use the resource name \"${NAME_SUFFIX}\""
        exit 1
    fi

    GATEWAY_NAME_SUFFIXES[${NAME_SUFFIX}]="${1}"
}

# sanitize_resource_name <string>
# Lowercase alphanumeric characters and hyphens only, no leading/trailing hyphens
function sanitize_resource_name() {
    echo "${1}" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9-]/-/g' | sed 's/^-\+\|-\+$//g'
}

# normalize_list <list>
# Turns a list separated by commas (or line breaks) into a comma-separated one without
# whitespace and without duplicated, leading and trailing commas
function normalize_list() {
    echo "${1}" | tr '\n\r\t' ',,,' | tr -d ' ' | sed 's/,\+/,/g;s/^,//;s/,$//'
}

# is_ip_address <value>
# Succeeds for an IPv4 or IPv6 address, optionally with a prefix length (CIDR range)
function is_ip_address() {
    local ADDRESS="${1%%/*}"
    local PREFIX_LENGTH=""
    local MAX_PREFIX_LENGTH=32

    if [[ "${1}" == */* ]]; then
        PREFIX_LENGTH="${1#*/}"
        [[ "${PREFIX_LENGTH}" =~ ^[0-9]{1,3}$ ]] || return 1
    fi

    if [[ "${ADDRESS}" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]]; then
        local OCTET
        for OCTET in "${BASH_REMATCH[@]:1}"; do
            (( 10#${OCTET} <= 255 )) || return 1
        done
    elif [[ "${ADDRESS}" =~ ^[0-9a-fA-F:]*:[0-9a-fA-F:]*$ ]]; then
        MAX_PREFIX_LENGTH=128

        # "::" may be used once, a single colon must not start or end the address
        [[ "${ADDRESS}" != *:::* && "${ADDRESS#*::}" != *::* ]] || return 1
        [[ "${ADDRESS}" != :[!:]* && "${ADDRESS}" != *[!:]: ]] || return 1

        local HEXTETS_STRING="${ADDRESS//::/:}"
        HEXTETS_STRING="${HEXTETS_STRING#:}"
        HEXTETS_STRING="${HEXTETS_STRING%:}"

        local -a HEXTETS=()
        if [ -n "${HEXTETS_STRING}" ]; then
            IFS=':' read -r -a HEXTETS <<< "${HEXTETS_STRING}"
        fi

        local HEXTET
        for HEXTET in "${HEXTETS[@]}"; do
            [[ "${HEXTET}" =~ ^[0-9a-fA-F]{1,4}$ ]] || return 1
        done

        if [[ "${ADDRESS}" == *::* ]]; then
            (( ${#HEXTETS[@]} <= 7 )) || return 1
        else
            (( ${#HEXTETS[@]} == 8 )) || return 1
        fi
    else
        return 1
    fi

    if [ -n "${PREFIX_LENGTH}" ]; then
        (( 10#${PREFIX_LENGTH} <= MAX_PREFIX_LENGTH )) || return 1
    fi
}

# is_ip_list <normalized-comma-separated-list>
# Succeeds when the list contains nothing but IP addresses and CIDR ranges
function is_ip_list() {
    # refuses line breaks and anything else that could not be a part of an address
    [[ "${1}" =~ ^[0-9a-fA-F:./,]*$ ]] || return 1

    local IP_ADDRESS
    local IFS=','

    for IP_ADDRESS in ${1}; do
        is_ip_address "${IP_ADDRESS}" || return 1
    done
}

# assert_ip_list <description> <normalized-comma-separated-list>
# The addresses end up in the NGINX configuration of the shared Gateway. An invalid one
# would be refused by NGINX and block the configuration changes of all the projects, or
# make the whole IP allowlist ineffective, so anything but an IP address or a CIDR range
# is refused.
function assert_ip_list() {
    if ! is_ip_list "${2}"; then
        echo -e "[${RED}ERROR${NO_COLOR}] ${1} contains something else than IP addresses and CIDR ranges: ${2}"
        exit 1
    fi
}

# assert_hostname <description> <hostname>
# The hostname ends up in resource names and manifests
function assert_hostname() {
    if ! [[ "${2}" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$ ]]; then
        echo -e "[${RED}ERROR${NO_COLOR}] ${1} contains \"${2}\", which is not a hostname"
        exit 1
    fi
}

# fetch_cloudflare_ips
# Prints the current IP ranges of the Cloudflare network (comma-separated), fails when
# they cannot be downloaded or do not look like a list of IP ranges
function fetch_cloudflare_ips() {
    local IP_RANGES_V4
    local IP_RANGES_V6
    local IP_RANGES

    IP_RANGES_V4=$(curl --fail --silent --show-error --max-time 10 https://www.cloudflare.com/ips-v4 2>/dev/null) || return 1
    IP_RANGES_V6=$(curl --fail --silent --show-error --max-time 10 https://www.cloudflare.com/ips-v6 2>/dev/null) || return 1

    if [ -z "${IP_RANGES_V4}" ] || [ -z "${IP_RANGES_V6}" ]; then
        return 1
    fi

    IP_RANGES=$(normalize_list "$(printf '%s\n%s\n' "${IP_RANGES_V4}" "${IP_RANGES_V6}" | tr -s '[:space:]' ',')")

    is_ip_list "${IP_RANGES}" || return 1

    echo "${IP_RANGES}"
}

# gateway_list_rendered_resources
# Reads manifests from the standard input and prints the resources rendered by the
# deployment in the format of "kubectl get -o name" (<kind>.<group>/<name>)
function gateway_list_rendered_resources() {
    LABEL="${GATEWAY_MANAGED_BY_LABEL}" VALUE="${GATEWAY_MANAGED_BY_VALUE}" yq e -N '
      select(.metadata.labels[strenv(LABEL)] == strenv(VALUE)) |
      (.kind | downcase) + "." + (.apiVersion | split("/") | .[0]) + "/" + .metadata.name
    ' -
}

# gateway_register_manifest <filename>
# Adds a manifest from the gateway directory to the webserver kustomization (once)
function gateway_register_manifest() {
    local KUSTOMIZATION_FILEPATH="${CONFIGURATION_TARGET_PATH}/kustomize/webserver/kustomization.yaml"

    if [ -z "$(RESOURCE="../../gateway/${1}" yq e '.resources[] | select(. == strenv(RESOURCE))' "${KUSTOMIZATION_FILEPATH}")" ]; then
        yq e -i ".resources += [\"../../gateway/${1}\"]" "${KUSTOMIZATION_FILEPATH}"
    fi
}

# gateway_replace_placeholders <filename> [KEY=value ...]
# Replaces the {{KEY}} placeholders in a file from the gateway directory. The placeholders
# of the shared Gateway ({{GATEWAY_NAME}}, {{GATEWAY_NAMESPACE}} and
# {{GATEWAY_HTTP_LISTENER_NAME}}) are always available.
function gateway_replace_placeholders() {
    local FILEPATH="${CONFIGURATION_TARGET_PATH}/gateway/${1}"
    local PLACEHOLDER
    local VALUE

    for PLACEHOLDER in \
        "GATEWAY_NAME=${GATEWAY_NAME}" \
        "GATEWAY_NAMESPACE=${GATEWAY_NAMESPACE}" \
        "GATEWAY_HTTP_LISTENER_NAME=${GATEWAY_HTTP_LISTENER_NAME}" \
        "${@:2}"
    do
        VALUE=$(printf '%s' "${PLACEHOLDER#*=}" | sed 's/[\\&|]/\\&/g')
        sed -i "s|{{${PLACEHOLDER%%=*}}}|${VALUE}|g" "${FILEPATH}"
    done
}

# gateway_render_template <template-filename> <target-filename> [KEY=value ...]
# Renders a manifest from a template: copies it, replaces the {{KEY}} placeholders
# and adds the manifest to the webserver kustomization.
function gateway_render_template() {
    gateway_api_enabled || return 0

    cp "${CONFIGURATION_TARGET_PATH}/gateway/${1}" "${CONFIGURATION_TARGET_PATH}/gateway/${2}"

    gateway_replace_placeholders "${@:2}"

    LABEL="${GATEWAY_MANAGED_BY_LABEL}" VALUE="${GATEWAY_MANAGED_BY_VALUE}" yq e -i '.metadata.labels[strenv(LABEL)] = strenv(VALUE)' "${CONFIGURATION_TARGET_PATH}/gateway/${2}"

    gateway_register_manifest "${2}"
}

# gateway_publish_hostname <hostname> [redirect-hostname]
# Prepares everything a hostname needs to be served over HTTPS, once per hostname:
# - a Certificate covering the hostname (and the redirect hostname),
# - HTTPS listeners in the ListenerSet of the project (named "https-<hostname>"),
# - a route redirecting plain HTTP requests to HTTPS,
# - a route redirecting the redirect hostname to the hostname (with the HSTS header).
function gateway_publish_hostname() {
    gateway_api_enabled || return 0

    local HOST="${1}"
    local REDIRECT_HOST="${2:-}"
    local GATEWAY_PATH="${CONFIGURATION_TARGET_PATH}/gateway"

    if [ -n "${GATEWAY_PUBLISHED_HOSTNAMES[${HOST}]:-}" ]; then
        return
    fi

    local LISTENER_HOST
    for LISTENER_HOST in "${HOST}" ${REDIRECT_HOST}; do
        gateway_claim_name_suffix "${LISTENER_HOST}"
        GATEWAY_PUBLISHED_HOSTNAMES[${LISTENER_HOST}]=1
        GATEWAY_LISTENERS_COUNT=$(( GATEWAY_LISTENERS_COUNT + 1 ))
    done

    if [ "${GATEWAY_LISTENERS_COUNT}" -gt "${GATEWAY_MAX_LISTENERS}" ]; then
        echo -e "[${RED}ERROR${NO_COLOR}] The project publishes more than ${GATEWAY_MAX_LISTENERS} hostnames (including the www/non-www counterparts), which is the limit of a ListenerSet"
        exit 1
    fi

    local NAME_SUFFIX
    NAME_SUFFIX="$(sanitize_resource_name "${HOST}")"
    local TLS_SECRET_NAME="tls-${NAME_SUFFIX}"
    local HOSTNAMES="${HOST}${REDIRECT_HOST:+,${REDIRECT_HOST}}"

    gateway_render_template ".certificate.yaml" "certificate-${NAME_SUFFIX}.yaml" "TLS_SECRET_NAME=${TLS_SECRET_NAME}"
    HOSTNAMES="${HOSTNAMES}" yq e -i '.spec.dnsNames = (strenv(HOSTNAMES) | split(","))' "${GATEWAY_PATH}/certificate-${NAME_SUFFIX}.yaml"

    if [ ! -f "${GATEWAY_PATH}/listener-set.yaml" ]; then
        gateway_render_template ".listener-set.yaml" "listener-set.yaml"
    fi

    for LISTENER_HOST in "${HOST}" ${REDIRECT_HOST}; do
        cp "${GATEWAY_PATH}/.listener.yaml" "${GATEWAY_PATH}/.listener-rendered.yaml"
        gateway_replace_placeholders ".listener-rendered.yaml" "HOSTNAME=${LISTENER_HOST}" "TLS_SECRET_NAME=${TLS_SECRET_NAME}"

        LISTENER_FILEPATH="${GATEWAY_PATH}/.listener-rendered.yaml" yq e -i '.spec.listeners += [load(strenv(LISTENER_FILEPATH))]' "${GATEWAY_PATH}/listener-set.yaml"
        rm "${GATEWAY_PATH}/.listener-rendered.yaml"
    done

    gateway_render_template ".http-route-redirect-https.yaml" "http-route-redirect-https-${NAME_SUFFIX}.yaml" "ROUTE_NAME=redirect-https-${NAME_SUFFIX}"
    HOSTNAMES="${HOSTNAMES}" yq e -i '.spec.hostnames = (strenv(HOSTNAMES) | split(","))' "${GATEWAY_PATH}/http-route-redirect-https-${NAME_SUFFIX}.yaml"

    if [ -n "${REDIRECT_HOST}" ]; then
        gateway_redirect_hostname "${REDIRECT_HOST}" "${HOST}" "hsts"
    fi
}

# gateway_redirect_hostname <from-hostname> <to-hostname> [hsts]
# Redirects a published hostname (it has to have its HTTPS listener) to another one,
# keeping the path. With "hsts" the redirect carries the HSTS header of the application.
function gateway_redirect_hostname() {
    gateway_api_enabled || return 0

    local NAME_SUFFIX
    NAME_SUFFIX="$(sanitize_resource_name "${1}")"
    local TARGET_FILENAME="http-route-redirect-hostname-${NAME_SUFFIX}.yaml"

    gateway_render_template ".http-route-redirect-hostname.yaml" "${TARGET_FILENAME}" \
        "ROUTE_NAME=redirect-hostname-${NAME_SUFFIX}" "REDIRECT_HOSTNAME=${1}" "HOSTNAME=${2}"

    if [ "${3:-}" = "hsts" ]; then
        if [ ! -f "${CONFIGURATION_TARGET_PATH}/gateway/snippets-filter-hsts.yaml" ]; then
            gateway_render_template ".snippets-filter-hsts.yaml" "snippets-filter-hsts.yaml"
        fi
        gateway_add_route_filter "${TARGET_FILENAME}" "SnippetsFilter" "hsts"
    fi
}

# gateway_add_route_filter <route-filename> <filter-kind> <filter-name>
# References an NGINX Gateway Fabric filter from every rule of the route
function gateway_add_route_filter() {
    gateway_api_enabled || return 0

    FILTER_KIND="${2}" FILTER_NAME="${3}" yq e -i '
      .spec.rules[].filters += [{
        "type": "ExtensionRef",
        "extensionRef": {"group": "gateway.nginx.org", "kind": strenv(FILTER_KIND), "name": strenv(FILTER_NAME)}
      }]
    ' "${CONFIGURATION_TARGET_PATH}/gateway/${1}"
}

# gateway_render_route <template-filename> <route-name> <allowed-ip-list> [KEY=value ...]
# Renders a route with a backend (the template gets the {{ROUTE_NAME}} placeholder) and,
# for a non-empty list, the IP allowlist restricting the access to it.
function gateway_render_route() {
    gateway_api_enabled || return 0

    gateway_render_template "${1}" "http-route-${2}.yaml" "ROUTE_NAME=${2}" "${@:4}"

    if [ -n "${3}" ]; then
        gateway_render_access_policy "${2}" "${3}"
    fi
}

# gateway_render_access_policy <route-name> <normalized-comma-separated-ip-list>
# Restricts the route to the given IP addresses / CIDR ranges
function gateway_render_access_policy() {
    gateway_api_enabled || return 0

    local -a IP_ADDRESS_LIST=()
    IFS=',' read -r -a IP_ADDRESS_LIST <<< "${2}"

    if [ "${#IP_ADDRESS_LIST[@]}" -eq 0 ] || [ "${#IP_ADDRESS_LIST[@]}" -gt "${GATEWAY_MAX_ACCESS_POLICY_RULES}" ]; then
        echo -e "[${RED}ERROR${NO_COLOR}] The IP allowlist of the route \"${1}\" has to contain 1 to ${GATEWAY_MAX_ACCESS_POLICY_RULES} addresses, ${#IP_ADDRESS_LIST[@]} given"
        exit 1
    fi

    gateway_render_template ".access-policy.yaml" "access-policy-${1}.yaml" "ROUTE_NAME=${1}"

    IP_ADDRESSES="${2}" yq e -i '
      .spec.rules = (
        strenv(IP_ADDRESSES) | split(",") | to_entries |
        map({"name": "ip-" + (.key | tostring), "source": {"type": "IPAddress", "ipAddress": {"address": .value}}})
      )
    ' "${CONFIGURATION_TARGET_PATH}/gateway/access-policy-${1}.yaml"
}

# Install package for slack notification
if [ -n "${SLACK_CHANNEL}" ]; then
    pip install requests
fi