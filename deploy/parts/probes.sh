#!/bin/bash -e

# Generates Prometheus Probe manifests for TTFB measurement via blackbox exporter.
# See docs/guides/ttfb-monitoring.md for the configuration format.

assertVariable "PROJECT_NAME"
assertVariable "CONFIGURATION_TARGET_PATH"
normalize_boolean "RUNNING_PRODUCTION"
assertVariable "RUNNING_PRODUCTION"

if [ -z "${NAME_OF_PROJECT}" ] || [ -z "${PROJECT_ENVIRONMENT}" ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] deploy/parts/probes.sh has to be sourced after deploy/parts/kubernetes-variables.sh (right before deploy/parts/deploy.sh)"
fi

# The part was sourced: deploy.sh stops the deployment when TTFB_PROBES is set
# without it, the probes would silently not be deployed.
TTFB_PROBES_PROCESSED=1

# Set to 1 in the environment the probes are deployed to. Only then deploy.sh
# checks and deletes the probes in the cluster, so nothing changes for the
# other environments and for the projects that do not source this part.
TTFB_PROBES_MANAGED=0

# Names and manifests of the probes generated in this run. deploy.sh deletes
# every probe created by this package that is not listed here, so the lists
# have to be initialized even when no probe is generated at all.
TTFB_PROBE_NAMES=()
TTFB_PROBE_FILES=()

# Set to 1 when a configured probe could not be generated (see the warnings
# below). deploy.sh then leaves the probes in the cluster untouched, so a
# configuration mistake does not delete probes that are already deployed.
TTFB_PROBES_INCOMPLETE=0

# What the part read, validate_configuration refuses TTFB_PROBES changed afterwards (unless the probes are switched off)
TTFB_PROBES_DECLARATION="$(declare -p TTFB_PROBES 2> /dev/null || true)"

# TTFB_PROBES_ENABLED=0 (in deploy-project.sh or as a CI/CD variable) switches the
# probes off: none is generated, and deploy.sh neither checks nor deletes the
# probes in the cluster, those deployed before stay.
if ! component_enabled "TTFB_PROBES"; then
    echo -e "Prepare TTFB probes [${YELLOW}SKIP${NO_COLOR}] switched off by TTFB_PROBES_ENABLED=0"
    return 0
fi

# An indexed array or a plain string (declare -A forgotten) would be read as a
# single probe of the type "0", and the probes deployed before would be deleted.
if declare -p TTFB_PROBES > /dev/null 2>&1 && [[ ! "$(declare -p TTFB_PROBES)" =~ ^declare\ -[a-zA-Z]*A ]]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] TTFB_PROBES has to be an associative array (declare -A TTFB_PROBES=(...)), see https://github.com/shopsys/deployment/blob/HEAD/docs/guides/ttfb-monitoring.md"
fi

if [ "${PROJECT_ENVIRONMENT}" != "prod" ]; then
    if declare -p TTFB_PROBES > /dev/null 2>&1 && [ ${#TTFB_PROBES[@]} -gt 0 ]; then
        echo -e "Prepare TTFB probes [${YELLOW}SKIP${NO_COLOR}] the probes are deployed only to the environment prod, this one is ${PROJECT_ENVIRONMENT}"
    fi
    return 0
fi

TTFB_PROBES_MANAGED=1

# Nothing is generated without TTFB_PROBES, deploy.sh then deletes the probes the package created before
if ! declare -p TTFB_PROBES >/dev/null 2>&1; then
    return 0
fi

if [ ${#TTFB_PROBES[@]} -eq 0 ]; then
    return 0
fi

echo "Prepare TTFB probes"

PROBE_TEMPLATE_PATH="${CONFIGURATION_TARGET_PATH}/manifest-templates/probe.template.yaml"
PROBES_DIR="${CONFIGURATION_TARGET_PATH}/probes"

if [ ! -f "${PROBE_TEMPLATE_PATH}" ]; then
    echo -e "    [${YELLOW}WARNING${NO_COLOR}] probe template ${PROBE_TEMPLATE_PATH} not found - skipping all TTFB probes"
    TTFB_PROBES_INCOMPLETE=1
    return 0
fi

mkdir -p "${PROBES_DIR}"

if [ -z "${FORCE_HTTP_AUTH_IN_PRODUCTION}" ]; then
    FORCE_HTTP_AUTH_IN_PRODUCTION=()
fi

TTFB_PROBES_DOMAIN=${TTFB_PROBES_DOMAIN:-DOMAIN_HOSTNAME_1}

# TTFB_PROBES_DOMAIN is the name of the variable with the domain, not the domain
if [[ ! "${TTFB_PROBES_DOMAIN}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
    echo -e "    [${YELLOW}WARNING${NO_COLOR}] TTFB_PROBES_DOMAIN has to be the name of the variable with the domain (e.g. DOMAIN_HOSTNAME_2), \"${TTFB_PROBES_DOMAIN}\" is not a name of a variable - skipping all TTFB probes"
    TTFB_PROBES_INCOMPLETE=1
    return 0
fi

DOMAIN=${!TTFB_PROBES_DOMAIN}

if [ -z "${DOMAIN}" ]; then
    echo -e "    [${YELLOW}WARNING${NO_COLOR}] domain variable ${TTFB_PROBES_DOMAIN} is not set - skipping all TTFB probes"
    TTFB_PROBES_INCOMPLETE=1
    return 0
fi

# HTTP auth, same rules as domains.sh. Applied once, because all probes
# target the same domain. Embed user:password@ before the hostname whenever:
#   - RUNNING_PRODUCTION != 1 (whole site is behind auth), or
#   - the domain is listed in FORCE_HTTP_AUTH_IN_PRODUCTION.
AUTH_PREFIX=""
if [ "${RUNNING_PRODUCTION}" != "1" ] || containsElement "${TTFB_PROBES_DOMAIN}" "${FORCE_HTTP_AUTH_IN_PRODUCTION[@]}"; then
    if [ -z "${HTTP_AUTH_CREDENTIALS}" ]; then
        echo -e "    [${YELLOW}WARNING${NO_COLOR}] HTTP auth is active for ${TTFB_PROBES_DOMAIN} but HTTP_AUTH_CREDENTIALS is not set - skipping all TTFB probes"
        TTFB_PROBES_INCOMPLETE=1
        return 0
    fi
    # Credentials are in the "username:password" format. Both parts are
    # URL-encoded, otherwise characters like "@", "/", "#", "?" or "%" would
    # produce an invalid URL or a URL pointing to a different host.
    AUTH_PREFIX="$(urlEncode "${HTTP_AUTH_CREDENTIALS%%:*}")"
    if [[ "${HTTP_AUTH_CREDENTIALS}" == *:* ]]; then
        AUTH_PREFIX="${AUTH_PREFIX}:$(urlEncode "${HTTP_AUTH_CREDENTIALS#*:}")"
    fi
    AUTH_PREFIX="${AUTH_PREFIX}@"
fi

# Sort keys for deterministic output (associative array iteration order is
# implementation-defined and would make snapshots and logs non-reproducible).
readarray -d '' -t SORTED_PROBE_TYPES < <(printf '%s\0' "${!TTFB_PROBES[@]}" | LC_ALL=C sort -z)

# Maps already used probe slugs to the probe type that produced them.
declare -A TTFB_PROBE_SLUGS=()

for PROBE_TYPE in "${SORTED_PROBE_TYPES[@]}"; do
    PROBE_PATH="${TTFB_PROBES[${PROBE_TYPE}]}"

    # Probe type consists of alphanumeric words optionally joined by single
    # hyphens (e.g. "Homepage", "Pre-list"). The type is used as-is for the
    # "type" label, its lowercased form is a valid DNS name used in the
    # resource name.
    if [[ ! "${PROBE_TYPE}" =~ ^[a-zA-Z0-9]+(-[a-zA-Z0-9]+)*$ ]] || [ ${#PROBE_TYPE} -gt 58 ]; then
        echo -e "    [${YELLOW}WARNING${NO_COLOR}] invalid probe type \"${PROBE_TYPE}\" (only letters and digits optionally separated by single hyphens are allowed, at most 58 characters) - skipped"
        TTFB_PROBES_INCOMPLETE=1
        continue
    fi

    # The domain is given by TTFB_PROBES_DOMAIN, a URL would be appended to it
    if [[ "${PROBE_PATH}" =~ ^[a-zA-Z][a-zA-Z0-9+.-]*:// ]]; then
        echo -e "    [${YELLOW}WARNING${NO_COLOR}] the value of the probe type \"${PROBE_TYPE}\" is a URL, a path on the domain of ${TTFB_PROBES_DOMAIN} is expected - skipped"
        TTFB_PROBES_INCOMPLETE=1
        continue
    fi

    # The path is used as it is written, only a missing leading slash is added:
    # "" probes the domain itself (https://www.example.com), "/" the domain
    # with a trailing slash (https://www.example.com/), so the URL of a probe
    # that already exists in the cluster can be kept exactly.
    if [ -n "${PROBE_PATH}" ] && [[ "${PROBE_PATH}" != /* ]]; then
        PROBE_PATH="/${PROBE_PATH}"
    fi

    PROBE_SLUG=$(echo "${PROBE_TYPE}" | tr '[:upper:]' '[:lower:]')

    # Types differing only in letter case would produce the same resource name
    # and one probe would silently overwrite the other.
    if [ -n "${TTFB_PROBE_SLUGS[${PROBE_SLUG}]}" ]; then
        configuration_error "    [${RED}ERROR${NO_COLOR}] probe types \"${TTFB_PROBE_SLUGS[${PROBE_SLUG}]}\" and \"${PROBE_TYPE}\" differ only in letter case and would both create the probe ttfb-${PROBE_SLUG} - rename or remove one of them"
    fi
    TTFB_PROBE_SLUGS[${PROBE_SLUG}]="${PROBE_TYPE}"

    PROBE_URL="https://${AUTH_PREFIX}${DOMAIN}${PROBE_PATH}"
    PROBE_FILENAME="probe-${PROBE_SLUG}.yaml"
    PROBE_FILE="${PROBES_DIR}/${PROBE_FILENAME}"

    cp "${PROBE_TEMPLATE_PATH}" "${PROBE_FILE}"

    # spec.prober.url of the template is replaced only when TTFB_PROBES_PROBER_URL is set
    PROBE_NAME="ttfb-${PROBE_SLUG}" \
    PROBE_URL="${PROBE_URL}" \
    PROBE_PROJECT="${NAME_OF_PROJECT}" \
    PROBE_TYPE_LABEL="${PROBE_TYPE}" \
    PROBE_PROBER_URL="${TTFB_PROBES_PROBER_URL:-}" \
    yq e -i '
        .metadata.name = strenv(PROBE_NAME) |
        .metadata.labels."app.kubernetes.io/managed-by" = "shopsys-deployment" |
        .metadata.labels."app.kubernetes.io/component" = "ttfb-probe" |
        .metadata.labels."app.kubernetes.io/name" = strenv(PROBE_NAME) |
        .spec.targets.staticConfig.static[0] = strenv(PROBE_URL) |
        .spec.targets.staticConfig.labels.project = strenv(PROBE_PROJECT) |
        .spec.targets.staticConfig.labels.type = strenv(PROBE_TYPE_LABEL) |
        with(select(strenv(PROBE_PROBER_URL) != ""); .spec.prober.url = strenv(PROBE_PROBER_URL))
    ' "${PROBE_FILE}"

    kustomization_add "webserver" "resources" "probes/${PROBE_FILENAME}"
    TTFB_PROBE_NAMES+=("ttfb-${PROBE_SLUG}")
    TTFB_PROBE_FILES+=("${PROBE_FILE}")

    printf '    [%b] %s\n' "${GREEN}OK${NO_COLOR}" "ttfb-${PROBE_SLUG} (${PROBE_TYPE}): ${DOMAIN}${PROBE_PATH}"
done

# AUTH_PREFIX holds the credentials
unset PROBE_TEMPLATE_PATH PROBES_DIR DOMAIN AUTH_PREFIX SORTED_PROBE_TYPES TTFB_PROBE_SLUGS
unset PROBE_TYPE PROBE_PATH PROBE_SLUG PROBE_URL PROBE_FILENAME PROBE_FILE
