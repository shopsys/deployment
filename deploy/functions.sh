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

        kustomization_insert_resource "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/continuous-deploy/kustomization.yaml" "../../../deployments/consumer-${NAME}.yaml"
        kustomization_insert_resource "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/first-deploy/kustomization.yaml" "../../../deployments/consumer-${NAME}.yaml"
        kustomization_insert_resource "${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/first-deploy-with-demo-data/kustomization.yaml" "../../../deployments/consumer-${NAME}.yaml"
    done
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

    SCRIPT="$(cat <<EOF
/^resources:[[:space:]]*\[/{
s|\[[[:space:]]*\]|[${2}]|
t
s|\[|[${2}, |
}
/^resources:[[:space:]]*\(#.*\)\{0,1\}\$/{
:item
n
/^[[:space:]]*\(#.*\)\{0,1\}\$/b item
/^[[:space:]]*- /{
s|^\([[:space:]]*\)- .*\$|\1- ${2}\\
&|
b
}
s|^|    - ${2}\\
|
}
EOF
)"

    sed -i "${SCRIPT}" "${1}"
}

##
# Environment variables
#
# The variables of ENVIRONMENT_VARIABLES and STOREFRONT_ENVIRONMENT_VARIABLES are written to the env of
# the containers listed in deploy/parts/environment-variables.sh. A container is described by
# "<manifest>:<container>":
# - <manifest> is a path relative to the kubernetes configuration (orchestration/kubernetes/ of the
#   project merged with the package),
# - <container> "containers[<n>]" is the container at the position. The package addresses its own
#   containers this way and writes the variables to the env positions from 0 on, replacing what is
#   there, as it always did - an overridden manifest gets the same env even if it renames the container
#   or defines an env of its own.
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

# write_environment_variables <manifest-filepath> <container> <first-env-index> [<name>=<value> ...]
# Writes the variables to the env of the container (see above) by a single yq call, to the env
# positions from <first-env-index> on, replacing what is there. The values are passed to yq in the
# environment and written by strenv(), so a value like 479411e7 or true stays a string.
function write_environment_variables() {
    local MANIFEST_FILEPATH="${1}"
    local CONTAINER="${2}"
    local FIRST_ENV_INDEX="${3}"
    local -a CONTAINER_PATHS
    local -a YQ_ENVIRONMENT=()
    local -a ENTRIES=()
    local VARIABLE
    local CONTAINER_PATH
    local INDEX
    local EXPRESSION=""

    if [[ "${CONTAINER}" =~ ^containers\[([0-9]+)\]$ ]]; then
        CONTAINER_PATHS=(".spec.template.spec.containers[${BASH_REMATCH[1]}]")
    else
        echo -e "[${RED}ERROR${NO_COLOR}] Container \"${CONTAINER}\" of ${MANIFEST_FILEPATH} is not addressed as containers[<n>]"
        exit 1
    fi

    for VARIABLE in "${@:4}"; do
        INDEX=${#ENTRIES[@]}
        YQ_ENVIRONMENT+=("ENV_NAME_${INDEX}=${VARIABLE%%=*}" "ENV_VALUE_${INDEX}=${VARIABLE#*=}")
        ENTRIES+=("{\"name\": strenv(ENV_NAME_${INDEX}), \"value\": strenv(ENV_VALUE_${INDEX})}")
    done

    if [ "${#ENTRIES[@]}" -eq 0 ]; then
        return 0
    fi

    for CONTAINER_PATH in "${CONTAINER_PATHS[@]}"; do
        for INDEX in "${!ENTRIES[@]}"; do
            EXPRESSION+=" | ${CONTAINER_PATH}.env[$(( FIRST_ENV_INDEX + INDEX ))] = ${ENTRIES[${INDEX}]}"
        done
    done

    env "${YQ_ENVIRONMENT[@]}" yq e -i "${EXPRESSION# | }" "${MANIFEST_FILEPATH}"
}

# environment_variables_to_containers <variables-map-name> <names-array-name> <containers-array-name>
# Gives the variables (<names-array-name>, see environment_variables_names) to every container of the
# array (see above)
function environment_variables_to_containers() {
    local -n TO_CONTAINERS_VARIABLES="${1}"
    local -n TO_CONTAINERS_NAMES="${2}"
    local -n TO_CONTAINERS_TARGETS="${3}"
    local TARGET
    local MANIFEST
    local CONTAINER
    local MANIFEST_FILEPATH
    local NAME
    local -a VARIABLES

    for TARGET in "${TO_CONTAINERS_TARGETS[@]}"; do
        IFS=":" read -r MANIFEST CONTAINER <<< "${TARGET}"
        MANIFEST_FILEPATH="${CONFIGURATION_TARGET_PATH}/${MANIFEST}"

        if [ -z "${MANIFEST}" ] || [ ! -f "${MANIFEST_FILEPATH}" ]; then
            echo -e "[${RED}ERROR${NO_COLOR}] ${3} contains \"${TARGET}\", but the manifest \"${MANIFEST}\" does not exist (the path is relative to orchestration/kubernetes/)"
            exit 1
        fi

        VARIABLES=()

        for NAME in "${TO_CONTAINERS_NAMES[@]}"; do
            VARIABLES+=("${NAME}=${TO_CONTAINERS_VARIABLES[${NAME}]}")
        done

        write_environment_variables "${MANIFEST_FILEPATH}" "${CONTAINER}" 0 "${VARIABLES[@]}"
    done
}

# Install package for slack notification
if [ -n "${SLACK_CHANNEL}" ]; then
    pip install requests
fi