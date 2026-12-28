#!/bin/bash -e

RED='\e[31m'
GREEN='\e[32m'
YELLOW='\e[33m'
NO_COLOR='\e[39m'

# assertVariable <name>
# Fails (2) when the variable is empty, the deployment stops by errexit. It notifies Slack as configuration_error does, but
# returns instead of exiting, as it always did.
function assertVariable() {
    var="$1"
    if [ -n "${!var}" ]; then
        return
    else
        echo "Variable $1 is not set"
        slack_notification "configuration-error" "Variable $1 is not set"
        return 2
    fi
}

# normalize_boolean <name> [<default>]
# Rewrites a switch to 1 or 0, or to true or false when its default is written so: deploy-project.sh and copies of the parts
# in projects compare it in this notation. An empty switch gets the default, without one it stays empty for assertVariable.
# Every part calls it before it reads the switch, which may be set after functions.sh is sourced.
function normalize_boolean() {
    local VALUE="${!1}" ON=1 OFF=0

    if [ "${2}" = "true" ] || [ "${2}" = "false" ]; then
        ON=true
        OFF=false
    fi

    if [ -z "${VALUE}" ]; then
        printf -v "${1}" '%s' "${2}"
        return
    fi

    VALUE="${VALUE#"${VALUE%%[![:space:]]*}"}"
    VALUE="${VALUE%"${VALUE##*[![:space:]]}"}"

    case "${VALUE,,}" in
        1|true|yes) VALUE="${ON}" ;;
        0|false|no) VALUE="${OFF}" ;;
        *) configuration_error "[${RED}ERROR${NO_COLOR}] ${1} has to be 1, true or yes, or 0, false or no, \"${!1}\" given" ;;
    esac

    printf -v "${1}" '%s' "${VALUE}"
}

# Directory of the configuration of the application relative to BASE_PATH, where domains_urls.yaml
# is (default: config, an older application may use app/config)
CONFIG_DIRECTORY=${CONFIG_DIRECTORY:-config}

function containsElement () {
    local e match="$1"
    shift
    for e; do
        [[ "$e" == "$match" ]] && return 0
    done
    return 1
}

# ready_pod_name <app>
# Prints the name of a running pod of the app (label app=<app>) that is not being deleted and whose
# containers are all ready, nothing when there is none. After a rollout, the pods of the previous
# version keep running during their termination grace period; a command run in one of them would be
# killed with it (exit code 137).
function ready_pod_name() {
    kubectl get pods --namespace="${PROJECT_NAME}" -l "app=${1}" -o json \
        | yq e -p json -o yaml '
            .items[] | select(.metadata.deletionTimestamp == null and .status.phase == "Running") |
            select((.status.containerStatuses | length) > 0 and ([.status.containerStatuses[] | select(.ready != true)] | length) == 0) |
            .metadata.name
          ' - \
        | head -n 1
}

# Percent-encodes a value so it can be safely used inside a URL (e.g. in the
# userinfo part). Everything except unreserved characters is encoded.
function urlEncode() {
    local encoded
    encoded=$(VALUE_TO_ENCODE="$1" yq -n 'strenv(VALUE_TO_ENCODE) | @uri')
    # yq encodes a space as "+", which is taken literally outside of a query string
    # (printf, because echo would take a value like "-n" as its option)
    printf '%s\n' "${encoded//+/%20}"
}

# slack_notification <start|end|error|configuration-error> [<reason>]
# Posts a message about the deployment to Slack when SLACK_CHANNEL is set (see docs/guides/slack-notifications.md). A
# notification never stops the deployment nor changes its exit status: whatever fails (the script, a request, a missing
# python), a warning is printed and the deployment goes on. python is called as a command, so that a function of that
# name defined by deploy-project.sh (a wrapper of python3, for example) is used; a missing python is found by type before
# the call, so that bash does not report it with a line number of this file. The reason (of configuration-error) is
# passed as an argument, so it reaches the script as it is, quotes, $ or -n included.
function slack_notification() {
    if [ -z "${SLACK_CHANNEL}" ]; then
        return 0
    fi

    if ! type python > /dev/null 2>&1; then
        echo -e "[${YELLOW}WARNING${NO_COLOR}] python is not available, the Slack notification was not sent"
    elif ! python "${DEPLOY_TARGET_PATH}/slack-notification.py" "$@"; then
        echo -e "[${YELLOW}WARNING${NO_COLOR}] Slack notification failed, the result of the deployment is not affected"
    fi

    return 0
}

# configuration_error_reason <text>
# Prints the first line of the text that is not empty, without the colours and the [ERROR] mark, cut to 300 characters
function configuration_error_reason() {
    local LINE COLOR

    while IFS= read -r LINE; do
        for COLOR in "${RED}" "${GREEN}" "${YELLOW}" "${NO_COLOR}"; do
            LINE="${LINE//"${COLOR}"/}"
        done

        LINE="${LINE#"${LINE%%[![:space:]]*}"}"
        LINE="${LINE#\[ERROR\]}"
        LINE="${LINE#"${LINE%%[![:space:]]*}"}"
        LINE="${LINE%"${LINE##*[![:space:]]}"}"

        if [ -n "${LINE}" ]; then
            if [ "${#LINE}" -gt 300 ]; then
                LINE="${LINE:0:297}..."
            fi

            printf '%s\n' "${LINE}"
            return 0
        fi
    done <<< "${1}"
}

# configuration_error [--reason <reason>] <message> [<detail>...]
# Stops the deployment on a mistake of the configuration found before the deployment changed anything on the cluster
# (the parts and validate_configuration, before the namespace is created): prints the message (by echo -e, it carries the
# colours of the caller) and the details as they are, notifies Slack that a check of the configuration stopped the
# deployment (slack_notification configuration-error) and exits with 1. Slack gets only the reason, by default the first
# line of the message, or of the first detail when the message is the [ERROR] mark only. The details may quote the output
# of kustomize or yq, which can contain the values of ENVIRONMENT_VARIABLES, so such a detail follows a message of its own:
# it stays in the log of the job and never reaches Slack. A stop after the namespace is created notifies the error (see
# runCommand), there something may have changed already.
function configuration_error() {
    local REASON="" DETAIL

    if [ "${1}" = "--reason" ]; then
        REASON="${2}"
        shift 2
    fi

    echo -e "${1}"

    for DETAIL in "${@:2}"; do
        printf '%s\n' "${DETAIL}"
    done

    if [ -z "${REASON}" ]; then
        REASON="${1}"$'\n'"${2:-}"
    fi

    slack_notification "configuration-error" "$(configuration_error_reason "${REASON}")"
    exit 1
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
    local CONSUMER NAME TRANSPORT_NAMES REPLICAS_COUNT

    for CONSUMER in "${DEFAULT_CONSUMERS[@]}"; do
        IFS=":" read -r NAME TRANSPORT_NAMES REPLICAS_COUNT <<< "$CONSUMER"

        create_consumer_deployment_manifest "${NAME}" "${TRANSPORT_NAMES}" "${REPLICAS_COUNT}"
    done
}

function create_consumer_deployment_manifest() {
    local NAME="$1"
    local TRANSPORT_NAMES="$2"
    local REPLICAS_COUNT="$3"

    local TEMPLATE_PATH="${CONFIGURATION_TARGET_PATH}/manifest-templates/consumer.template.yaml"
    local CONSUMER_MANIFEST_PATH="${CONFIGURATION_TARGET_PATH}/deployments/consumer-${NAME}.yaml"

    cp "${TEMPLATE_PATH}" "${CONSUMER_MANIFEST_PATH}"

    sed -i "s|{{NAME}}|${NAME}|g" "${CONSUMER_MANIFEST_PATH}"
    sed -i "s|{{TRANSPORT_NAMES}}|${TRANSPORT_NAMES}|g" "${CONSUMER_MANIFEST_PATH}"
    sed -i "s|{{REPLICAS_COUNT}}|${REPLICAS_COUNT}|g" "${CONSUMER_MANIFEST_PATH}"

    add_migrate_application_resource "../../../deployments/consumer-${NAME}.yaml"
}

# Adds a manifest (path relative to the kustomization directories) to all migrate-application kustomizations
function add_migrate_application_resource() {
    local RESOURCE_PATH="$1"
    local DEPLOY_TYPE

    for DEPLOY_TYPE in continuous-deploy first-deploy first-deploy-with-demo-data; do
        kustomization_insert_resource "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/${DEPLOY_TYPE}/kustomization.yaml" "${RESOURCE_PATH}"
    done
}

function create_consumer_hpa_manifest() {
    local NAME="$1"
    local MIN_REPLICAS="$2"
    local MAX_REPLICAS="$3"
    local SCALE_THRESHOLD="$4"
    local QUEUE_NAMES_LIST="$5"

    local TEMPLATE_PATH="${CONFIGURATION_TARGET_PATH}/manifest-templates/consumer-hpa.template.yaml"
    local CONSUMER_HPA_MANIFEST_PATH="${CONFIGURATION_TARGET_PATH}/autoscaling/consumer-${NAME}.yaml"

    mkdir -p "${CONFIGURATION_TARGET_PATH}/autoscaling"
    cp "${TEMPLATE_PATH}" "${CONSUMER_HPA_MANIFEST_PATH}"

    local QUEUE_NAMES="" QUEUE_NAME
    for QUEUE_NAME in ${QUEUE_NAMES_LIST}; do
        if [ -n "${QUEUE_NAMES}" ]; then
            QUEUE_NAMES="${QUEUE_NAMES}, "
        fi
        QUEUE_NAMES="${QUEUE_NAMES}\"${QUEUE_NAME}\""
    done

    sed -i "s|{{NAME}}|${NAME}|g" "${CONSUMER_HPA_MANIFEST_PATH}"
    sed -i "s|{{MIN_REPLICAS}}|${MIN_REPLICAS}|g" "${CONSUMER_HPA_MANIFEST_PATH}"
    sed -i "s|{{MAX_REPLICAS}}|${MAX_REPLICAS}|g" "${CONSUMER_HPA_MANIFEST_PATH}"
    sed -i "s|{{SCALE_THRESHOLD}}|${SCALE_THRESHOLD}|g" "${CONSUMER_HPA_MANIFEST_PATH}"
    sed -i "s|{{QUEUE_NAMES}}|${QUEUE_NAMES}|g" "${CONSUMER_HPA_MANIFEST_PATH}"

    add_migrate_application_resource "../../../autoscaling/consumer-${NAME}.yaml"
}

# The manifests of the consumer autoscalers generated by parts/consumers.sh, one per line
function consumer_hpa_manifests() {
    compgen -G "${CONFIGURATION_TARGET_PATH}/autoscaling/consumer-*.yaml" || true
}

# Prints the consumer autoscalers (label consumer-autoscaling=true) deployed in the namespace that parts/consumers.sh did not generate,
# as kubectl get -o name prints them
function stale_consumer_hpas() {
    local WANTED_HPAS="" DEPLOYED_HPAS DEPLOYED_HPA MANIFEST

    while IFS= read -r MANIFEST; do
        if [ -n "${MANIFEST}" ]; then
            WANTED_HPAS+=$(yq e -N '.metadata.name' "${MANIFEST}")$'\n' || return 1
        fi
    done < <(consumer_hpa_manifests)

    DEPLOYED_HPAS=$(kubectl get hpa -l consumer-autoscaling=true --namespace="${PROJECT_NAME}" -o name) || return 1

    for DEPLOYED_HPA in ${DEPLOYED_HPAS}; do
        if ! grep -Fqx -- "${DEPLOYED_HPA##*/}" <<< "${WANTED_HPAS}"; then
            echo "${DEPLOYED_HPA}"
        fi
    done
}

# Fails before the crons are locked and the configuration is applied when the consumer autoscalers cannot be deployed: kubectl apply is not
# atomic, an autoscaler rejected by the API server in the middle of it (e.g. minReplicas 0 without the HPAScaleToZero feature gate) or a missing
# permission to list or delete the autoscalers would stop the deployment half done. A dry run is authorized and validated as the real request.
function check_consumer_hpas() {
    local MANIFEST STALE_HPAS STALE_HPA
    local -a FILES=()

    STALE_HPAS=$(stale_consumer_hpas) || return 1

    for STALE_HPA in ${STALE_HPAS}; do
        kubectl delete "${STALE_HPA}" --dry-run=server --namespace="${PROJECT_NAME}" > /dev/null || return 1
    done

    while IFS= read -r MANIFEST; do
        if [ -n "${MANIFEST}" ]; then
            FILES+=(-f "${MANIFEST}")
        fi
    done < <(consumer_hpa_manifests)

    if [ "${#FILES[@]}" -gt 0 ]; then
        kubectl apply --dry-run=server --namespace="${PROJECT_NAME}" "${FILES[@]}" > /dev/null || return 1
    fi
}

# Deletes the consumer autoscalers that are no longer deployed
function delete_stale_consumer_hpas() {
    local STALE_HPAS STALE_HPA

    STALE_HPAS=$(stale_consumer_hpas) || return 1

    for STALE_HPA in ${STALE_HPAS}; do
        kubectl delete "${STALE_HPA}" --namespace="${PROJECT_NAME}" || return 1
    done
}

# TTFB probes (see parts/probes.sh)

# ttfb_stale_probes_selector
# Prints the label selector of the TTFB probes created by the package that parts/probes.sh did not generate in this run
function ttfb_stale_probes_selector() {
    local SELECTOR="app.kubernetes.io/managed-by=shopsys-deployment,app.kubernetes.io/component=ttfb-probe"

    if [ "${#TTFB_PROBE_NAMES[@]}" -gt 0 ]; then
        SELECTOR+=",app.kubernetes.io/name notin ($(IFS=,; echo "${TTFB_PROBE_NAMES[*]}"))"
    fi

    echo "${SELECTOR}"
}

# A yq expression printing a Probe as tab separated fields: <name>, <created by the package: true|false>, <what identifies the measured
# series>, url:<its targets without credentials> (the prefix keeps the field non-empty, read would skip an empty one)
TTFB_PROBE_SUMMARY='[
    .metadata.name,
    (.metadata.labels."app.kubernetes.io/managed-by" == "shopsys-deployment" and .metadata.labels."app.kubernetes.io/component" == "ttfb-probe"),
    "job " + (.spec.jobName // "-") + ", project " + (.spec.targets.staticConfig.labels.project // "-") + ", type " + (.spec.targets.staticConfig.labels.type // "-"),
    "url:" + ([(.spec.targets.staticConfig.static // [])[] | sub("://[^/?#]*@"; "://***@")] | join(" "))
] | map(tostring | sub("[\t\n\r\"]"; " ")) | @tsv'

# A yq expression printing, one per line, the fields of a Probe that kubectl apply removes from a probe it takes over when they were set
# by the last kubectl apply of the probe and the generated probe does not have them. The fields the package sets itself are left out.
TTFB_PROBE_FIELDS='[
    ((.metadata.labels // {}) | keys | .[] | select(test("^app\\.kubernetes\\.io/(managed-by|component|name)$") | not) | "metadata.labels." + .),
    ((.spec.targets.staticConfig.labels // {}) | keys | .[] | select(. != "project" and . != "type") | "spec.targets.staticConfig.labels." + .),
    (select(.spec.targets.staticConfig.relabelingConfigs) | "spec.targets.staticConfig.relabelingConfigs"),
    (select(.spec.metricRelabelings) | "spec.metricRelabelings")
] | .[]'

# ttfb_probes_redact
# Leaves the credentials out of the URLs in the text on its input (an error of kubectl may quote the probe it refused)
function ttfb_probes_redact() {
    sed -E 's|://[^/?#[:space:]"\\]*@|://***@|g'
}

# check_ttfb_probes
# Fails before the crons are locked and anything is applied when the TTFB probes cannot be deployed (a cluster without the Probe CRD, a
# missing permission, a probe refused by the API server): the probes are applied together with the webserver and kubectl apply is not
# atomic. A dry run is authorized and validated as the real request.
# Prints what the deployment does with the probes that are in the namespace already, so taking over the probes created by other means
# can be followed in the log of the deployment, and fails when a probe taken over would not keep its series. The credentials of a URL
# are never printed.
function check_ttfb_probes() {
    local DEPLOYED_JSON DEPLOYED_PROBES OUTPUT MANIFEST NAME CREATED_BY_PACKAGE IDENTITY URL FIELD FIELDS LOST_LABELS LOST_FIELDS
    local WANTED_JOB="" REFUSED=0
    local -a FILES=()
    local -A WANTED_PROBES=() WANTED_FIELDS=() WANTED_URLS=() WANTED_BY_IDENTITY=()

    for MANIFEST in "${TTFB_PROBE_FILES[@]}"; do
        IFS=$'\t' read -r NAME CREATED_BY_PACKAGE IDENTITY URL < <(yq e -N "${TTFB_PROBE_SUMMARY}" "${MANIFEST}") || return 1
        WANTED_PROBES["${NAME}"]="${IDENTITY}"
        WANTED_FIELDS["${NAME}"]=$'\n'"$(yq e -N "${TTFB_PROBE_FIELDS}" "${MANIFEST}")"$'\n'
        WANTED_URLS["${NAME}"]="${URL#url:}"
        WANTED_BY_IDENTITY["${IDENTITY}"]="${NAME}"
        WANTED_JOB="${IDENTITY%%,*}"
        FILES+=(-f "${MANIFEST}")
    done

    DEPLOYED_JSON=$(kubectl get probes.monitoring.coreos.com --namespace="${PROJECT_NAME}" -o json) || return 1
    DEPLOYED_PROBES=$(yq e -N -p json -o yaml ".items[] | ${TTFB_PROBE_SUMMARY}" - <<< "${DEPLOYED_JSON}") || return 1

    while IFS=$'\t' read -r NAME CREATED_BY_PACKAGE IDENTITY URL; do
        if [ -z "${NAME}" ]; then
            continue
        fi

        if [ -n "${WANTED_PROBES[${NAME}]+set}" ] && [ "${CREATED_BY_PACKAGE}" = "true" ]; then
            if [ "${IDENTITY}" != "${WANTED_PROBES[${NAME}]}" ]; then
                echo -e "    [${YELLOW}WARNING${NO_COLOR}] ${NAME} changes from \"${IDENTITY}\" to \"${WANTED_PROBES[${NAME}]}\", its metrics start as new series"
            fi
        elif [ -n "${WANTED_PROBES[${NAME}]+set}" ]; then
            # Taking a probe over is meant to keep its series, so what would end them silently stops the deployment
            if [ "${IDENTITY}" != "${WANTED_PROBES[${NAME}]}" ]; then
                if [ "${IDENTITY,,}" = "${WANTED_PROBES[${NAME}],,}" ]; then
                    echo -e "    [${RED}ERROR${NO_COLOR}] ${NAME} would change from \"${IDENTITY}\" to \"${WANTED_PROBES[${NAME}]}\" and its metrics would start as new series. Write its type in TTFB_PROBES as the existing probe has it to keep its series, or delete ${NAME} from the cluster to start new ones"
                else
                    echo -e "    [${RED}ERROR${NO_COLOR}] ${NAME} would change from \"${IDENTITY}\" to \"${WANTED_PROBES[${NAME}]}\" and its metrics would start as new series. The package cannot generate the probe as it is, delete ${NAME} from the cluster to start new series"
                fi
                REFUSED=1
                continue
            fi

            # kubectl apply removes what the last kubectl apply of the object set and the generated probe does not have
            LOST_LABELS=""
            LOST_FIELDS=""
            if FIELDS=$(NAME="${NAME}" yq e -N -p json -o yaml '.items[] | select(.metadata.name == strenv(NAME)) | .metadata.annotations."kubectl.kubernetes.io/last-applied-configuration" // ""' - <<< "${DEPLOYED_JSON}" 2> /dev/null) \
                && { [ -z "${FIELDS}" ] || FIELDS=$(yq e -N -p json -o yaml "${TTFB_PROBE_FIELDS}" - <<< "${FIELDS}" 2> /dev/null); }; then
                while IFS= read -r FIELD; do
                    if [ -z "${FIELD}" ] || [[ "${WANTED_FIELDS[${NAME}]}" == *$'\n'"${FIELD}"$'\n'* ]]; then
                        continue
                    elif [[ "${FIELD}" == metadata.labels.* ]]; then
                        LOST_LABELS+="${LOST_LABELS:+, }${FIELD}"
                    else
                        LOST_FIELDS+="${LOST_FIELDS:+, }${FIELD}"
                    fi
                done <<< "${FIELDS}"
            else
                echo -e "    [${YELLOW}WARNING${NO_COLOR}] the last applied configuration of ${NAME} cannot be read, what the probe loses by being taken over was not checked"
            fi

            if [ -n "${LOST_FIELDS}" ]; then
                echo -e "    [${RED}ERROR${NO_COLOR}] ${NAME} would lose ${LOST_FIELDS} (set by its last kubectl apply, the generated probe does not have it) and its metrics would start as new series. Add it to the probe template to keep its series, or delete ${NAME} from the cluster to start new ones"
                REFUSED=1
                continue
            fi

            echo "    ${NAME} is in the namespace already and was not created by this package, it is taken over"

            if [ -n "${LOST_LABELS}" ]; then
                echo -e "    [${YELLOW}WARNING${NO_COLOR}] ${NAME} loses ${LOST_LABELS} (set by its last kubectl apply, the generated probe does not have it). If Prometheus selects the probes by it, the page is no longer measured: add it to the probe template"
            fi
        elif [ "${CREATED_BY_PACKAGE}" = "true" ]; then
            if [ "${TTFB_PROBES_INCOMPLETE:-0}" = "1" ]; then
                echo "    ${NAME} was not generated, it is kept, because some probes were skipped"
            else
                echo "    ${NAME} is no longer configured, it is deleted"
            fi
        elif [ -n "${WANTED_BY_IDENTITY[${IDENTITY}]+set}" ]; then
            echo -e "    [${YELLOW}WARNING${NO_COLOR}] ${NAME} was not created by this package and measures the same series as ${WANTED_BY_IDENTITY[${IDENTITY}]} (${IDENTITY}), the page is measured twice until ${NAME} is deleted"
        elif [ -n "${WANTED_JOB}" ] && [ "${IDENTITY%%,*}" = "${WANTED_JOB}" ]; then
            echo "    ${NAME} was not created by this package and is not configured in TTFB_PROBES, it is left untouched (add its type to TTFB_PROBES to take it over)"
        fi

        if [ -n "${WANTED_PROBES[${NAME}]+set}" ] && [ -n "${URL#url:}" ] && [ "${URL#url:}" != "${WANTED_URLS[${NAME}]}" ]; then
            echo "    ${NAME} probes ${WANTED_URLS[${NAME}]} instead of ${URL#url:}"
        fi
    done <<< "${DEPLOYED_PROBES}"

    if [ "${REFUSED}" = "1" ]; then
        return 1
    fi

    if [ "${TTFB_PROBES_INCOMPLETE:-0}" != "1" ]; then
        if ! OUTPUT=$(kubectl delete probes.monitoring.coreos.com --namespace="${PROJECT_NAME}" --selector="$(ttfb_stale_probes_selector)" --dry-run=server 2>&1 > /dev/null); then
            ttfb_probes_redact <<< "${OUTPUT}"
            return 1
        fi
    fi

    if [ "${#FILES[@]}" -gt 0 ]; then
        # the warnings of a successful dry run are left out (kubectl warns about every probe it takes over)
        if ! OUTPUT=$(kubectl apply --dry-run=server --namespace="${PROJECT_NAME}" "${FILES[@]}" 2>&1 > /dev/null); then
            ttfb_probes_redact <<< "${OUTPUT}"
            return 1
        fi
    fi
}

# kustomization_insert_resource <kustomization-filepath> <resource>
# Inserts the resource as the first item of the top-level "resources:" of a kustomization. It is
# used by the merge step, which projects run in the image of the application without yq, so it
# uses sed only (GNU sed and BusyBox sed). The item gets the indentation of the existing items,
# so the kustomization stays valid YAML whatever its indentation (an overridden kustomization
# or one written by yq may use 2 spaces). Comments and blank lines before the first item are
# skipped, "resources:" without items gets an item indented by 4 spaces and an inline list
# ("resources: [...]") gets the resource inline.
function kustomization_insert_resource() {
    local SCRIPT

    # Single quotes, not a here-document in a command substitution: bash 5.1 and older (Debian bullseye
    # and older images of applications) join the lines ending with an escaped backslash in it
    SCRIPT='/^resources:[[:space:]]*\[/{
s|\[[[:space:]]*\]|['"${2}"']|
t
s|\[|['"${2}"', |
}
/^resources:[[:space:]]*\(#.*\)\{0,1\}$/{
:item
n
/^[[:space:]]*\(#.*\)\{0,1\}$/b item
/^[[:space:]]*- /{
s|^\([[:space:]]*\)- .*$|\1- '"${2}"'\
&|
b
}
s|^|    - '"${2}"'\
|
}'

    sed -i "${SCRIPT}" "${1}"
}

##
# Components that can be switched off
#
# The Storefront, RabbitMQ and Gotenberg are deployed by default. A project that does not use some of
# them (e.g. an older application without the Storefront) switches them off by STOREFRONT_ENABLED=0,
# RABBITMQ_ENABLED=0 or GOTENBERG_ENABLED=0, in deploy-project.sh or as a CI/CD variable (they are
# read when the project is deployed). A switched off component is not deployed, waited for, scaled,
# configured nor cleaned, and nothing is applied for it. Its resources deployed earlier are not deleted
# (see report_leftover_resources).
##

STOREFRONT_ENABLED=${STOREFRONT_ENABLED:-1}
RABBITMQ_ENABLED=${RABBITMQ_ENABLED:-1}
GOTENBERG_ENABLED=${GOTENBERG_ENABLED:-1}

SWITCHABLE_COMPONENTS=(STOREFRONT RABBITMQ GOTENBERG)

# component_enabled <component>
# Succeeds when the component is deployed (an empty switch means it is), see normalize_boolean
function component_enabled() {
    local SWITCH="${1}_ENABLED"

    normalize_boolean "${SWITCH}" 1
    [ "${!SWITCH}" = "1" ]
}

# component_manifests <component>
# Prints the manifests of the component in the kustomizations (relative to the configuration)
function component_manifests() {
    case "${1}" in
        STOREFRONT) echo "deployments/storefront.yaml services/storefront.yaml podDisruptionBudgets/storefront.yaml" ;;
        RABBITMQ) echo "deployments/rabbitmq.yaml services/rabbitmq.yaml ingress/ingress-rabbitmq.yaml" ;;
        GOTENBERG) echo "deployments/gotenberg.yaml services/gotenberg.yaml" ;;
    esac
}

# component_resources <component>
# Prints the resources of the component as the kustomizations build them (<kind>/<name>)
function component_resources() {
    case "${1}" in
        STOREFRONT) echo "Deployment/storefront Service/storefront PodDisruptionBudget/storefront" ;;
        RABBITMQ) echo "StatefulSet/rabbitmq Service/rabbitmq Ingress/rabbitmq-domain" ;;
        GOTENBERG) echo "Deployment/gotenberg Service/gotenberg" ;;
    esac
}

# component_cluster_resources <component>
# Prints the resources the component leaves in the namespace of the project, as "kubectl get -o name"
# prints them: the autoscaler of the Storefront is added to the kustomization webserver only while the
# Storefront is enabled (parts/autoscaling.sh), the persistent volume claim of RabbitMQ is created by
# its StatefulSet
function component_cluster_resources() {
    case "${1}" in
        STOREFRONT) echo "deployment.apps/storefront service/storefront poddisruptionbudget.policy/storefront horizontalpodautoscaler.autoscaling/storefront" ;;
        RABBITMQ) echo "statefulset.apps/rabbitmq service/rabbitmq ingress.networking.k8s.io/rabbitmq-domain persistentvolumeclaim/rabbitmq-data-rabbitmq-0" ;;
        GOTENBERG) echo "deployment.apps/gotenberg service/gotenberg" ;;
    esac
}

##
# Environment variables
#
# The variables of ENVIRONMENT_VARIABLES and STOREFRONT_ENVIRONMENT_VARIABLES are written to the env of
# the containers listed in deploy/parts/environment-variables.sh, followed by the containers of the
# project (ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS and STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS).
# A container is described by "<manifest>:<container>[:<variable>,<variable>,...]":
# - <manifest> is a path relative to the kubernetes configuration (orchestration/kubernetes/ of the
#   project merged with the package),
# - <container> is the name of a container or an init container of the pod template of the manifest,
#   the variables the container does not define yet are added to the end of its env,
# - <container> "containers[<n>]" is the container at the position. The package addresses its own
#   containers this way and writes the variables to the env positions from 0 on, replacing what is
#   there, as it always did - an overridden manifest gets the same env even if it renames the container
#   or defines an env of its own,
# - the listed variables, if any, limit the variables given to the container.
##

# environment_variables_names <variables-map-name> <names-array-name>
# Fills the array with the names of the variables of the map in the order of the map, a variable
# with an empty value is reported and left out
function environment_variables_names() {
    local -n NAMES_OF_VARIABLES="${1}"
    local -n NAMES_RESULT="${2}"
    local NAME

    NAMES_RESULT=()

    for NAME in "${!NAMES_OF_VARIABLES[@]}"; do
        if [ -z "${NAMES_OF_VARIABLES[${NAME}]}" ]; then
            echo "Variable '${NAME}' couldn't be set because it's empty"
        else
            NAMES_RESULT+=("${NAME}")
        fi
    done
}

# write_environment_variables <manifest-filepath> <container> <first-env-index|append> [<name>=<value> ...]
# Writes the variables to the env of the container (see above) by a single yq call: to the env
# positions from <first-env-index> on, replacing what is there, or with "append" the variables the
# container does not define yet to the end of its env. The values are passed to yq in the environment
# and written by strenv(), so a value like 479411e7 or true stays a string.
function write_environment_variables() {
    local MANIFEST_FILEPATH="${1}"
    local CONTAINER="${2}"
    local FIRST_ENV_INDEX="${3}"
    local -a CONTAINER_PATHS
    local -a YQ_ENVIRONMENT=()
    local -a ENTRIES=()
    local -a DEFINED_NAMES=()
    local VARIABLE
    local CONTAINER_PATH
    local INDEX
    local EXPRESSION=""

    if [[ "${CONTAINER}" =~ ^containers\[([0-9]+)\]$ ]]; then
        CONTAINER_PATHS=(".spec.template.spec.containers[${BASH_REMATCH[1]}]")
    else
        # The lists are traversed only in the documents having them, yq would add them as null
        # otherwise (in a strategic merge patch, null deletes the list of the patched resource)
        CONTAINER_PATHS=(
            '(select(.spec.template.spec.initContainers | tag == "!!seq") | .spec.template.spec.initContainers[] | select(.name == strenv(CONTAINER_NAME)))'
            '(select(.spec.template.spec.containers | tag == "!!seq") | .spec.template.spec.containers[] | select(.name == strenv(CONTAINER_NAME)))'
        )
        YQ_ENVIRONMENT+=("CONTAINER_NAME=${CONTAINER}")
    fi

    if [ "${FIRST_ENV_INDEX}" = "append" ]; then
        # yq gives "," a lower precedence than "|"
        mapfile -t DEFINED_NAMES < <(env "${YQ_ENVIRONMENT[@]}" yq ea "($(IFS=,; echo "${CONTAINER_PATHS[*]}")) | .env[].name" "${MANIFEST_FILEPATH}")
    fi

    for VARIABLE in "${@:4}"; do
        if [ "${FIRST_ENV_INDEX}" = "append" ]; then
            if containsElement "${VARIABLE%%=*}" "${DEFINED_NAMES[@]}"; then
                continue
            fi

            DEFINED_NAMES+=("${VARIABLE%%=*}")
        fi

        INDEX=${#ENTRIES[@]}
        YQ_ENVIRONMENT+=("ENV_NAME_${INDEX}=${VARIABLE%%=*}" "ENV_VALUE_${INDEX}=${VARIABLE#*=}")
        ENTRIES+=("{\"name\": strenv(ENV_NAME_${INDEX}), \"value\": strenv(ENV_VALUE_${INDEX})}")
    done

    if [ "${#ENTRIES[@]}" -eq 0 ]; then
        return 0
    fi

    for CONTAINER_PATH in "${CONTAINER_PATHS[@]}"; do
        if [ "${FIRST_ENV_INDEX}" = "append" ]; then
            EXPRESSION+=" | ${CONTAINER_PATH}.env += [$(IFS=,; echo "${ENTRIES[*]}")]"
        else
            for INDEX in "${!ENTRIES[@]}"; do
                EXPRESSION+=" | ${CONTAINER_PATH}.env[$(( FIRST_ENV_INDEX + INDEX ))] = ${ENTRIES[${INDEX}]}"
            done
        fi
    done

    env "${YQ_ENVIRONMENT[@]}" yq e -i "${EXPRESSION# | }" "${MANIFEST_FILEPATH}"
}

# environment_variables_to_containers <variables-map-name> <names-array-name> <containers-array-name>
# Gives the variables (<names-array-name>, see environment_variables_names) to every container of the
# array (see above). A container addressed by its name is checked first: a manifest with an unquoted
# placeholder, a missing container or a listed variable that is not defined stops the deployment.
function environment_variables_to_containers() {
    local -n TO_CONTAINERS_VARIABLES="${1}"
    local -n TO_CONTAINERS_NAMES="${2}"
    local -n TO_CONTAINERS_TARGETS="${3}"
    local TARGET
    local MANIFEST
    local CONTAINER
    local LISTED_NAMES
    local MANIFEST_FILEPATH
    local FIRST_ENV_INDEX
    local NAME
    local -a NAMES
    local -a VARIABLES

    for TARGET in "${TO_CONTAINERS_TARGETS[@]}"; do
        IFS=":" read -r MANIFEST CONTAINER LISTED_NAMES <<< "${TARGET}"
        MANIFEST_FILEPATH="${CONFIGURATION_TARGET_PATH}/${MANIFEST}"

        if [ -z "${MANIFEST}" ] || [ ! -f "${MANIFEST_FILEPATH}" ]; then
            configuration_error "[${RED}ERROR${NO_COLOR}] ${3} contains \"${TARGET}\", but the manifest \"${MANIFEST}\" does not exist (the path is relative to orchestration/kubernetes/)"
        fi

        if [[ "${CONTAINER}" =~ ^containers\[[0-9]+\]$ ]]; then
            FIRST_ENV_INDEX=0
        else
            FIRST_ENV_INDEX="append"

            # yq would read an unquoted placeholder ({{TAG}}) as a mapping and rewrite it
            if grep -qE '(:|-)[[:space:]]+\{\{' "${MANIFEST_FILEPATH}"; then
                configuration_error "[${RED}ERROR${NO_COLOR}] ${3} contains \"${TARGET}\", but the manifest \"${MANIFEST}\" contains an unquoted placeholder, quote it (e.g. image: \"{{TAG}}\")"
            fi

            # yq gives "," a lower precedence than "|"
            if [ "$(CONTAINER_NAME="${CONTAINER}" yq ea '[((select(.spec.template.spec.initContainers | tag == "!!seq") | .spec.template.spec.initContainers[]), (select(.spec.template.spec.containers | tag == "!!seq") | .spec.template.spec.containers[])) | select(.name == strenv(CONTAINER_NAME))] | length' "${MANIFEST_FILEPATH}")" = "0" ]; then
                configuration_error "[${RED}ERROR${NO_COLOR}] ${3} contains \"${TARGET}\", but the manifest \"${MANIFEST}\" has no container or init container named \"${CONTAINER}\" in spec.template.spec"
            fi
        fi

        VARIABLES=()

        if [ -n "${LISTED_NAMES}" ]; then
            IFS="," read -r -a NAMES <<< "${LISTED_NAMES// /}"

            for NAME in "${NAMES[@]}"; do
                if [ -z "${TO_CONTAINERS_VARIABLES[${NAME}]+set}" ]; then
                    configuration_error "[${RED}ERROR${NO_COLOR}] ${3} contains \"${TARGET}\", but the variable \"${NAME}\" is not defined in ${1}"
                fi

                # A variable with an empty value is not set (see environment_variables_names)
                if containsElement "${NAME}" "${TO_CONTAINERS_NAMES[@]}"; then
                    VARIABLES+=("${NAME}=${TO_CONTAINERS_VARIABLES[${NAME}]}")
                fi
            done
        else
            for NAME in "${TO_CONTAINERS_NAMES[@]}"; do
                VARIABLES+=("${NAME}=${TO_CONTAINERS_VARIABLES[${NAME}]}")
            done
        fi

        write_environment_variables "${MANIFEST_FILEPATH}" "${CONTAINER}" "${FIRST_ENV_INDEX}" "${VARIABLES[@]}"
    done
}

##
# Patches and additional resources of the project
#
# Manifests placed into orchestration/kubernetes/patches/<directory>/ are added to the patches
# (strategic merge patches) and manifests placed into orchestration/kubernetes/resources/<directory>/
# to the resources of the kustomization the directory is named after (kustomize/<directory>).
# The migrate-application/ directory stands for all the migrate-application kustomizations.
# Files and directories starting with a dot are ignored. The manifests are registered by
# kubernetes-variables.sh.
##

# Kustomizations the project can add patches and resources to
PROJECT_KUSTOMIZATIONS=(
    "webserver"
    "cron"
    "migrate-application/continuous-deploy"
    "migrate-application/first-deploy"
    "migrate-application/first-deploy-with-demo-data"
)

# project_kustomize_directories <kustomization>
# Prints the directories (in patches/ and resources/) whose manifests are added to the
# kustomization, the more specific one last, so its patches are applied after the shared ones
function project_kustomize_directories() {
    if [[ "${1}" == migrate-application/* ]]; then
        echo "migrate-application"
    fi

    echo "${1}"
}

# assert_project_kustomize_files <patches|resources>
# A manifest that would not be deployed must not be ignored silently. Fails on a directory that
# is not named after a kustomization (e.g. a typo), on a file placed outside of such a directory
# and on a file that is not a .yaml or .yml manifest.
function assert_project_kustomize_files() {
    local DIRECTORY_PATH="${CONFIGURATION_TARGET_PATH}/${1}"
    local -a DIRECTORIES=("${PROJECT_KUSTOMIZATIONS[@]}" "migrate-application")
    local DIRECTORIES_LIST
    local FILEPATH
    local RELATIVE_PATH

    if [ ! -d "${DIRECTORY_PATH}" ]; then
        return 0
    fi

    DIRECTORIES_LIST="$(printf ', %s' "${DIRECTORIES[@]}")"
    DIRECTORIES_LIST="${DIRECTORIES_LIST:2}"

    while IFS= read -r -d '' FILEPATH; do
        RELATIVE_PATH="${FILEPATH#"${DIRECTORY_PATH}/"}"

        if [ -d "${FILEPATH}" ]; then
            if ! containsElement "${RELATIVE_PATH}" "${DIRECTORIES[@]}"; then
                configuration_error "[${RED}ERROR${NO_COLOR}] Directory orchestration/kubernetes/${1}/${RELATIVE_PATH} is not named after a kustomization, use one of: ${DIRECTORIES_LIST}"
            fi
        elif [[ "${RELATIVE_PATH}" != */* ]]; then
            configuration_error "[${RED}ERROR${NO_COLOR}] File orchestration/kubernetes/${1}/${RELATIVE_PATH} has to be placed into a directory named after a kustomization: ${DIRECTORIES_LIST}"
        elif [[ "${RELATIVE_PATH}" != *.yaml && "${RELATIVE_PATH}" != *.yml ]]; then
            configuration_error "[${RED}ERROR${NO_COLOR}] File orchestration/kubernetes/${1}/${RELATIVE_PATH} is not a .yaml or .yml manifest (files and directories starting with a dot are ignored)"
        fi
    done < <(find "${DIRECTORY_PATH}" -mindepth 1 -name '.*' -prune -o -print0)
}

# list_project_kustomize_files <patches|resources> <directory>
# Prints the manifests of the directory (NUL-terminated) in a stable alphabetical order
function list_project_kustomize_files() {
    local DIRECTORY_PATH="${CONFIGURATION_TARGET_PATH}/${1}/${2}"

    if [ ! -d "${DIRECTORY_PATH}" ]; then
        return 0
    fi

    find "${DIRECTORY_PATH}" -mindepth 1 -maxdepth 1 ! -type d ! -name '.*' \( -name '*.yaml' -o -name '*.yml' \) -print0 | LC_ALL=C sort -z
}

# project_patch_not_deployed <patch-filepath> [<kind>/<name> ...]
# Succeeds when the patch patches only the given resources, which are not deployed (the resources of a
# switched off component): kustomize would fail on a patch whose target does not exist. The patched
# resources are left in PROJECT_PATCH_TARGETS. A patch of both such and other resources stops the
# deployment, it could be applied only as a whole.
function project_patch_not_deployed() {
    local PATCH_FILEPATH="${1}"
    local -a TARGETS=()
    local -a NOT_DEPLOYED_TARGETS=()
    local TARGET

    mapfile -t TARGETS < <(yq e -N 'select(.kind != null) | .kind + "/" + .metadata.name' "${PATCH_FILEPATH}")

    for TARGET in "${TARGETS[@]}"; do
        if containsElement "${TARGET}" "${@:2}"; then
            NOT_DEPLOYED_TARGETS+=("${TARGET}")
        fi
    done

    PROJECT_PATCH_TARGETS="${NOT_DEPLOYED_TARGETS[*]}"

    if [ "${#NOT_DEPLOYED_TARGETS[@]}" -eq 0 ]; then
        return 1
    fi

    if [ "${#NOT_DEPLOYED_TARGETS[@]}" -ne "${#TARGETS[@]}" ]; then
        configuration_error "[${RED}ERROR${NO_COLOR}] orchestration/kubernetes/${PATCH_FILEPATH#"${CONFIGURATION_TARGET_PATH}/"} patches resources that are not deployed (${PROJECT_PATCH_TARGETS// /, }) together with other resources, it can be applied only as a whole. Move the patches of the resources that are not deployed into a file of their own."
    fi
}

# kustomization_entry <kustomization> <filepath-relative-to-configuration>
# Prints the path of the file relative to the kustomization
function kustomization_entry() {
    # The migrate-application kustomizations are nested one level deeper
    if [[ "${1}" == */* ]]; then
        echo "../../../${2}"
    else
        echo "../../${2}"
    fi
}

# kustomization_add <kustomization> <patches|resources> <filepath-relative-to-configuration>
# Adds a strategic merge patch or a resource to a kustomization (once). The kustomization keeps
# the indentation of the package (4 spaces): kustomization_insert_resource copes with any
# indentation, but deploy-project.sh scripts of projects may still add items by the former
# sed "/resources:/a\    - ..." idiom, which works with 4 spaces only.
function kustomization_add() {
    local KUSTOMIZATION_FILEPATH="${CONFIGURATION_TARGET_PATH}/kustomize/${1}/kustomization.yaml"
    local ENTRY

    ENTRY=$(kustomization_entry "${1}" "${3}")

    if [ "${2}" = "patches" ]; then
        if [ -z "$(ENTRY="${ENTRY}" yq e '.patches[] | select(.path == strenv(ENTRY)) | .path' "${KUSTOMIZATION_FILEPATH}")" ]; then
            ENTRY="${ENTRY}" yq -I4 e -i '.patches += [{"path": strenv(ENTRY)}]' "${KUSTOMIZATION_FILEPATH}"
        fi
    else
        if ! kustomization_has_resource "${1}" "${3}"; then
            ENTRY="${ENTRY}" yq -I4 e -i '.resources += [strenv(ENTRY)]' "${KUSTOMIZATION_FILEPATH}"
        fi
    fi
}

# kustomization_has_resource <kustomization> <filepath-relative-to-configuration>
# Succeeds when the resources of the kustomization contain the file
function kustomization_has_resource() {
    [ -n "$(ENTRY="$(kustomization_entry "${1}" "${2}")" yq e '.resources[] | select(. == strenv(ENTRY))' "${CONFIGURATION_TARGET_PATH}/kustomize/${1}/kustomization.yaml")" ]
}

# kustomization_remove_resource <kustomization> <filepath-relative-to-configuration>
# Removes the file from the resources of the kustomization, a kustomization without it is not
# touched. The line of the item is deleted, so the kustomization keeps its formatting and the later
# edits keep working, whatever indentation they expect (kustomization_insert_resource, yq, or the
# sed "/resources:/a\    - ..." idiom of deploy-project.sh scripts). An item written otherwise
# (e.g. an inline list) is removed by yq.
function kustomization_remove_resource() {
    local KUSTOMIZATION_FILEPATH="${CONFIGURATION_TARGET_PATH}/kustomize/${1}/kustomization.yaml"
    local ENTRY_PATTERN

    if ! kustomization_has_resource "${1}" "${2}"; then
        return 0
    fi

    ENTRY_PATTERN=$(kustomization_entry "${1}" "${2}" | sed 's/[][\.*^$|]/\\&/g')
    sed -i "\\|^[[:space:]]*-[[:space:]]\\{1,\\}[\"']\\{0,1\\}${ENTRY_PATTERN}[\"']\\{0,1\\}[[:space:]]*\$|d" "${KUSTOMIZATION_FILEPATH}"

    if kustomization_has_resource "${1}" "${2}"; then
        ENTRY="$(kustomization_entry "${1}" "${2}")" yq -I4 e -i 'del(.resources[] | select(. == strenv(ENTRY)))' "${KUSTOMIZATION_FILEPATH}"
    fi
}

# assert_kustomization_builds <kustomization>
# deploy.sh builds most of the kustomizations only after the application is migrated, a patch
# whose target does not exist or an invalid manifest would fail the deployment there
function assert_kustomization_builds() {
    local KUSTOMIZE_ERROR

    if ! KUSTOMIZE_ERROR=$(kustomize build --load-restrictor LoadRestrictionsNone "${CONFIGURATION_TARGET_PATH}/kustomize/${1}" 2>&1 > /dev/null); then
        # the error of kustomize may quote a manifest with the values of the environment variables, it stays in the log
        configuration_error "[${RED}ERROR${NO_COLOR}] The patches and resources of the project cannot be applied to the kustomization ${1}:" "${KUSTOMIZE_ERROR}"
    fi
}

# assert_first_container_kept <kustomization> <deployment>
# deploy.sh runs its commands (kubectl exec without a container name) in the first container of
# the webserver-php-fpm and cron pods. A strategic merge patch moves the containers it lists to
# the beginning of the list, so a patch of another container would make that one the first.
function assert_first_container_kept() {
    local EXPECTED_CONTAINER_NAME
    local CONTAINER_NAME

    EXPECTED_CONTAINER_NAME=$(yq e '.spec.template.spec.containers[0].name' "${CONFIGURATION_TARGET_PATH}/deployments/${2}.yaml")
    CONTAINER_NAME=$(kustomize build --load-restrictor LoadRestrictionsNone "${CONFIGURATION_TARGET_PATH}/kustomize/${1}" 2> /dev/null \
        | DEPLOYMENT_NAME="${2}" yq e 'select(.kind == "Deployment" and .metadata.name == strenv(DEPLOYMENT_NAME)) | .spec.template.spec.containers[0].name' -)

    if [ -n "${CONTAINER_NAME}" ] && [ "${CONTAINER_NAME}" != "${EXPECTED_CONTAINER_NAME}" ]; then
        configuration_error "[${RED}ERROR${NO_COLOR}] The patches of the project make \"${CONTAINER_NAME}\" the first container of the ${2} deployment instead of \"${EXPECTED_CONTAINER_NAME}\", which the deployment runs its commands in. A strategic merge patch moves the containers it lists to the beginning of the list, list \"- name: ${EXPECTED_CONTAINER_NAME}\" as the first container in the patch."
    fi
}

##
# Validation of the configuration
#
# deploy.sh deploys cron and the webserver only after the application is migrated, while the
# maintenance page is turned on. A configuration that cannot be deployed would fail there and leave
# the site in maintenance, so everything that can be checked without the cluster is checked before
# the deployment starts.
##

# configuration_placeholders
# Prints the placeholders ({{NAME}}) of the manifests on the standard input, separated by commas
function configuration_placeholders() {
    grep -oE '\{\{[A-Za-z0-9_]+\}\}' | sort -u | awk 'BEGIN { ORS = "" } { print (NR > 1 ? ", " : "") $0 }'
}

# The resources the deployment applies (<kind>/<name> on separate lines), set by validate_configuration
DEPLOYED_RESOURCES=""

# configuration_deploys <kind>/<name>
# Succeeds when the deployment applies the resource (see validate_configuration)
function configuration_deploys() {
    grep -qxF "${1}" <<< "${DEPLOYED_RESOURCES}"
}

# configuration_variables_pointing_at <host>
# Prints the names of the environment variables of the containers in the manifests on the standard
# input whose values point at the host (e.g. amqp://user:password@rabbitmq:5672/...), separated by commas
function configuration_variables_pointing_at() {
    HOST="${1}" yq e -N '
      .. | select(tag == "!!map") | select(.env | tag == "!!seq") | .env[] |
      select((.value // "" | tostring) | test("(@|//)" + strenv(HOST) + "(:|/|$)")) | .name
    ' - | sort -u | awk 'BEGIN { ORS = "" } { print (NR > 1 ? ", " : "") $0 }'
}

# validate_configuration <migrate-application-kustomization>
# Builds what the deployment applies - the kustomizations migrate-application/<kustomization>, cron
# and webserver - and checks it:
# - the first deployment of a production environment stops the deployment, it drops all tables of the database,
# - a kustomization that cannot be built stops the deployment (e.g. a missing nginx.yaml),
# - a placeholder that was not replaced (a variable missing in VARS) stops the deployment when it
#   is in an image, the pods could not start, and it is reported anywhere else,
# - the RabbitMQ management Ingress without a hostname (a catch-all of the ingress class) stops the
#   deployment,
# - a resource of a switched off component stops the deployment (e.g. a stale overridden kustomization),
# - deploy/consumers.yaml without parts/consumers.sh sourced stops the deployment (its consumers would not be deployed),
# - the configuration of the project relying on a switched off component is reported: an nginx
#   upstream of the Storefront, environment variables pointing at RabbitMQ or Gotenberg.
# Prints nothing when everything is fine. The applied resources are kept in DEPLOYED_RESOURCES.
function validate_configuration() {
    local -a ERRORS=()
    local -a WARNINGS=()
    local -a CONFIGURATIONS=("kustomization migrate-application/${1}" "kustomization cron" "kustomization webserver")
    local CONFIGURATION
    local CONFIGURATION_PATH
    local MANIFESTS
    local ALL_MANIFESTS=""
    local WEBSERVER_MANIFESTS=""
    local RESOURCES
    local RESOURCE
    local COMPONENT
    local PLACEHOLDERS
    local MESSAGE
    local IMAGE_LINE='^[[:space:]]*(-[[:space:]]+)?image:[[:space:]]'

    if [[ "${1}" == first-deploy* ]] && [ "${RUNNING_PRODUCTION}" = "1" ]; then
        ERRORS+=("FIRST_DEPLOY=1 is not allowed with RUNNING_PRODUCTION=1, because the first deployment drops all tables of the database. To deploy over existing data, set FIRST_DEPLOY=0. To deploy a new production environment for the first time, set RUNNING_PRODUCTION=0 for that deployment, see https://github.com/shopsys/deployment/blob/HEAD/docs/getting-started/installation.md")
    fi

    DEPLOYED_RESOURCES=""

    for CONFIGURATION in "${CONFIGURATIONS[@]}"; do
        CONFIGURATION_PATH="${CONFIGURATION#* }"

        if ! MANIFESTS=$(kustomize build --load-restrictor LoadRestrictionsNone "${CONFIGURATION_TARGET_PATH}/kustomize/${CONFIGURATION_PATH}" 2> /dev/null); then
            # the assignment of a failing command would stop the deployment (errexit)
            MESSAGE=$(kustomize build --load-restrictor LoadRestrictionsNone "${CONFIGURATION_TARGET_PATH}/kustomize/${CONFIGURATION_PATH}" 2>&1 > /dev/null) || true
            ERRORS+=("The ${CONFIGURATION} cannot be built:"$'\n'"${MESSAGE}")
            continue
        fi

        PLACEHOLDERS=$(grep -E "${IMAGE_LINE}" <<< "${MANIFESTS}" | configuration_placeholders)
        if [ -n "${PLACEHOLDERS}" ]; then
            ERRORS+=("The images of the ${CONFIGURATION} contain placeholders that were not replaced: ${PLACEHOLDERS}. Add the variables to VARS in deploy-project.sh.")
        fi

        PLACEHOLDERS=$(grep -vE "${IMAGE_LINE}" <<< "${MANIFESTS}" | configuration_placeholders)
        if [ -n "${PLACEHOLDERS}" ]; then
            WARNINGS+=("The ${CONFIGURATION} contains placeholders that were not replaced: ${PLACEHOLDERS}. Add the variables to VARS in deploy-project.sh if they should be replaced.")
        fi

        if [ "$(yq ea '[select(.kind == "Ingress" and .metadata.name == "rabbitmq-domain") | .spec.rules[] | select(.host == null)] | length' - <<< "${MANIFESTS}")" != "0" ]; then
            ERRORS+=("The ${CONFIGURATION} contains the RabbitMQ management Ingress (rabbitmq-domain) without a hostname, it would be a catch-all of the ingress class. Source deploy/parts/domain-rabbitmq-management.sh to publish the management, or remove the Ingress from your kustomization.")
        fi

        RESOURCES=$(yq e -N 'select(.kind != null) | .kind + "/" + .metadata.name' - <<< "${MANIFESTS}")
        DEPLOYED_RESOURCES+="${RESOURCES}"$'\n'
        ALL_MANIFESTS+="${MANIFESTS}"$'\n---\n'

        if [ "${CONFIGURATION}" = "kustomization webserver" ]; then
            WEBSERVER_MANIFESTS="${MANIFESTS}"
        fi

        for COMPONENT in "${SWITCHABLE_COMPONENTS[@]}"; do
            if component_enabled "${COMPONENT}"; then
                continue
            fi

            for RESOURCE in $(component_resources "${COMPONENT}"); do
                if grep -qxF "${RESOURCE}" <<< "${RESOURCES}"; then
                    ERRORS+=("${COMPONENT}_ENABLED=0, but the ${CONFIGURATION} still deploys ${RESOURCE} (e.g. an overridden kustomization.yaml listing it under another path, or a manifest of the project). Remove it, or set ${COMPONENT}_ENABLED=1.")
                fi
            done
        done
    done

    # nginx does not start when it cannot resolve the host of an upstream, and it runs in the pod of PHP-FPM
    if ! component_enabled "STOREFRONT" \
        && grep -vE '^[[:space:]]*#' <<< "${WEBSERVER_MANIFESTS}" | grep -qE '(^|[^A-Za-z0-9_.-])storefront:[0-9]+'
    then
        WARNINGS+=("STOREFRONT_ENABLED=0, but the kustomization webserver refers to storefront:3000 (e.g. an upstream in orchestration/kubernetes/configmap/nginx.yaml). nginx does not start when it cannot resolve the host of an upstream, remove the Storefront from the nginx configuration of your project.")
    fi

    if ! component_enabled "RABBITMQ"; then
        MESSAGE=$(configuration_variables_pointing_at "rabbitmq" <<< "${ALL_MANIFESTS}")
        if [ -n "${MESSAGE}" ]; then
            WARNINGS+=("RABBITMQ_ENABLED=0, but the environment variables ${MESSAGE} point at the RabbitMQ of the project (the host rabbitmq), which is not deployed. Use another transport (e.g. doctrine://default) or broker, unless the host is provided otherwise.")
        fi
    fi

    if ! component_enabled "RABBITMQ" && [ -n "$(consumer_hpa_manifests)" ]; then
        WARNINGS+=("RABBITMQ_ENABLED=0, but consumers are autoscaled by the backlog of the queues of the RabbitMQ of the project, which is not deployed. Without the metric the autoscalers do not scale and the consumers do not get the replicas declared in deploy/consumers.yaml. Set ENABLE_CONSUMER_AUTOSCALING=false, unless the metric is provided otherwise.")
    fi

    if ! component_enabled "GOTENBERG"; then
        MESSAGE=$(configuration_variables_pointing_at "gotenberg" <<< "${ALL_MANIFESTS}")
        if [ -n "${MESSAGE}" ]; then
            WARNINGS+=("GOTENBERG_ENABLED=0, but the environment variables ${MESSAGE} point at the Gotenberg of the project (the host gotenberg), which is not deployed. Change them, unless the host is provided otherwise.")
        fi
    fi

    # Without the part the consumers of consumers.yaml would not be deployed, while their autoscalers would be deleted as no longer deployed
    if [ -f "${BASE_PATH}/deploy/consumers.yaml" ] && [ "${CONSUMERS_YAML_PROCESSED:-0}" != "1" ]; then
        ERRORS+=("deploy/consumers.yaml exists, but deploy/parts/consumers.sh was not sourced, so its consumers would not be deployed. Source it in deploy-project.sh before deploy/parts/environment-variables.sh, see https://github.com/shopsys/deployment/blob/HEAD/docs/guides/consumers.md")
    fi

    # Without the part the probes would silently not be deployed, unless they are switched off
    if declare -p TTFB_PROBES > /dev/null 2>&1 && [ "${#TTFB_PROBES[@]}" -gt 0 ] && [ "${TTFB_PROBES_PROCESSED:-0}" != "1" ] && component_enabled "TTFB_PROBES"; then
        ERRORS+=("TTFB_PROBES is set, but deploy/parts/probes.sh was not sourced, so the probes would not be deployed. Source it in deploy-project.sh right before deploy/parts/deploy.sh (or switch the probes off by TTFB_PROBES_ENABLED=0), see https://github.com/shopsys/deployment/blob/HEAD/docs/guides/ttfb-monitoring.md")
    fi

    # The part reads TTFB_PROBES when it is sourced: probes declared after it would not be deployed, and those deployed before would be deleted.
    # Switched off, the part does not read TTFB_PROBES at all.
    if [ "${TTFB_PROBES_PROCESSED:-0}" = "1" ] && [ "$(declare -p TTFB_PROBES 2> /dev/null || true)" != "${TTFB_PROBES_DECLARATION:-}" ] && component_enabled "TTFB_PROBES"; then
        ERRORS+=("TTFB_PROBES was changed after deploy/parts/probes.sh was sourced, so the deployed probes would not match it. Declare TTFB_PROBES in deploy-project.sh before the part is sourced, see https://github.com/shopsys/deployment/blob/HEAD/docs/guides/ttfb-monitoring.md")
    fi

    for MESSAGE in "${WARNINGS[@]}"; do
        echo -e "[${YELLOW}WARNING${NO_COLOR}] ${MESSAGE}"
    done

    for MESSAGE in "${ERRORS[@]}"; do
        echo -e "[${RED}ERROR${NO_COLOR}] ${MESSAGE}"
    done

    # Slack gets the first line of the first error only, an error of kustomize may quote a manifest with the values of the
    # environment variables
    if [ "${#ERRORS[@]}" -eq 1 ]; then
        configuration_error --reason "${ERRORS[0]}" "The configuration cannot be deployed, nothing was deployed."
    elif [ "${#ERRORS[@]}" -gt 1 ]; then
        configuration_error --reason "${#ERRORS[@]} errors, the first: $(configuration_error_reason "${ERRORS[0]}")" "The configuration cannot be deployed, nothing was deployed."
    fi
}

# report_leftover_resources <resource>...
# kubectl apply never deletes anything, so resources of earlier deployments that the deployment no
# longer applies stay in the namespace. Those of the given resources (as "kubectl get -o name" prints
# them) that exist are reported with the command deleting them. They are never deleted
# automatically: a wrong setting must not delete anything (e.g. RabbitMQ with its queues).
function report_leftover_resources() {
    local LEFTOVER_RESOURCES

    if [ "$#" -eq 0 ]; then
        return 0
    fi

    LEFTOVER_RESOURCES=$(kubectl get "$@" --namespace="${PROJECT_NAME}" --ignore-not-found -o name 2> /dev/null) || true

    if [ -n "${LEFTOVER_RESOURCES}" ]; then
        echo ""
        echo -e "[${YELLOW}WARNING${NO_COLOR}] The namespace still contains resources of earlier deployments that this deployment does not deploy:"
        echo "${LEFTOVER_RESOURCES}" | sed 's/^/    /'
        echo "They are not deleted automatically. Delete them once they are not needed:"
        echo "    kubectl delete --namespace=${PROJECT_NAME} ${LEFTOVER_RESOURCES//$'\n'/ }"

        if grep -q '^persistentvolumeclaim/' <<< "${LEFTOVER_RESOURCES}"; then
            echo "The persistent volume claim holds the data of RabbitMQ, including the messages that were not consumed yet."
        fi

        echo "See https://github.com/shopsys/deployment/blob/HEAD/docs/reference/leftover-resources.md"
    fi
}

# Install the package of the Slack notifications, without it the notifications are not sent and the deployment goes on
# (see slack_notification, pip is called as a command and checked by type before the call for the same reasons)
if [ -n "${SLACK_CHANNEL}" ]; then
    if ! type pip > /dev/null 2>&1; then
        echo -e "[${YELLOW}WARNING${NO_COLOR}] pip is not available, requests for the Slack notifications was not installed"
    elif ! pip install requests; then
        echo -e "[${YELLOW}WARNING${NO_COLOR}] pip install requests for the Slack notifications failed, the result of the deployment is not affected"
    fi
fi

# Copies of the parts in projects compare the variables without normalizing them. At the end of the file, because an invalid
# value needs configuration_error and the package installed above.
normalize_boolean "RUNNING_PRODUCTION"
normalize_boolean "FIRST_DEPLOY" 0
