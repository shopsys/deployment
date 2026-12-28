#!/bin/bash
# Deploy simulation: runs deploy/parts/deploy.sh of the package with stand-ins of kubectl, curl,
# openssl, sleep, date, python and pip (bin/) on copies of the generated configuration. The commands the
# deployment would run and the resources it would apply are recorded in
# var/deploy-simulation-<deployment>/deploy.log, which the test runner compares like the
# generated manifests (deploy-<deployment>.log). The stand-ins of python and pip (the Slack
# notifications) are on PATH in the merge and the generation too, where they print their records.
#
# Variables a scenario may set (before simulate_deploy is called):
# - DEPLOY_SIMULATIONS: the deployments to simulate, each one of
#     continuous-deploy            FIRST_DEPLOY=0, the project is deployed already
#     first-deploy                 FIRST_DEPLOY=1 and RUNNING_PRODUCTION=0 (1 is refused), the namespace is empty
#     first-deploy-with-demo-data  the same with FIRST_DEPLOY_LOAD_DEMO_DATA=1
#   (default: continuous-deploy first-deploy)
# - DEPLOY_SIMULATION_FIRST_DEPLOY: the value of FIRST_DEPLOY of continuous-deploy instead of 0 (empty: not set)
# - DEPLOY_SIMULATION_FAIL: glob patterns of the commands that fail, matched against
#   "kubectl <arguments>", "curl <arguments>", "pip <arguments>" or "python <type> [<reason>]" of a
#   Slack notification (e.g. "kubectl rollout status *", "python start"); a failing wait
#   for the completion of the migration job means the job failed, a failing curl gets 503
# - DEPLOY_SIMULATION_CURL_STATUSES: the status codes the calls of curl get in turn (e.g. 503 200), the last one repeats
# - DEPLOY_SIMULATION_WITHOUT_PYTHON=1: neither python nor pip is on PATH (read by simulation_prepare_commands)
# - DEPLOY_SIMULATION_EXISTING_RESOURCES: resources existing in the namespace of a project that is
#   deployed already, as "kubectl get -o name" prints them (e.g. deployment.apps/storefront); the
#   autoscalers whose names start with "consumer" are the autoscalers of the consumers
#   (horizontalpodautoscaler.autoscaling/consumer-order)
# - DEPLOY_SIMULATION_EXISTING_PROBES: Probe objects existing in the namespace of a project that is
#   deployed already, "<name>|<owner>|<job>|<project>|<type>[|<extra>[|<url>]]": created by the
#   package (with its labels) or by other means, with the job name and the project and type labels
#   of the target (e.g. "ttfb-homepage|other|ttfb|myproject|Homepage"), see bin/kubectl
# All but DEPLOY_SIMULATION_FIRST_DEPLOY are arrays (or strings with an item per line).

DEPLOY_SIMULATION_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# simulation_link_commands <directory> <source-directory>...
# Links the commands of the source directories into the directory (the first one of a name wins, as on PATH), except python
# and pip, so that PATH can be built without them
function simulation_link_commands() {
    local TARGET_DIR="${1}"
    local SOURCE_DIR COMMAND_PATH NAME
    local -a COMMAND_PATHS=()
    local -A LINKED=()

    mkdir -p "${TARGET_DIR}"

    for SOURCE_DIR in "${@:2}"; do
        for COMMAND_PATH in "${SOURCE_DIR}"/*; do
            NAME="${COMMAND_PATH##*/}"

            if [[ "${NAME}" == python* || "${NAME}" == pip* ]] || [ -n "${LINKED[${NAME}]+set}" ] || [ -d "${COMMAND_PATH}" ] || [ ! -x "${COMMAND_PATH}" ]; then
                continue
            fi

            LINKED["${NAME}"]=1
            COMMAND_PATHS+=("${COMMAND_PATH}")
        done
    done

    if [ "${#COMMAND_PATHS[@]}" -gt 0 ]; then
        ln -s "${COMMAND_PATHS[@]}" "${TARGET_DIR}/"
    fi
}

# simulation_commands_on_path
# Called when scenario-base.sh is sourced: puts the stand-ins of python and pip (bin/) on PATH of the merge and the
# generation, where deploy/functions.sh installs requests and the checks of the configuration notify Slack when
# SLACK_CHANNEL is set. The other stand-ins are put on PATH only by simulate_deploy.
function simulation_commands_on_path() {
    local COMMANDS_DIR="${BASE_PATH}/var/simulation-commands"

    mkdir -p "${COMMANDS_DIR}"
    ln -sfn "${DEPLOY_SIMULATION_PATH}/bin/python" "${COMMANDS_DIR}/python"
    ln -sfn "${DEPLOY_SIMULATION_PATH}/bin/pip" "${COMMANDS_DIR}/pip"
    export PATH="${COMMANDS_DIR}:${PATH}"
}

# simulation_prepare_commands
# Called by run_merge and run_generate before deploy/functions.sh is sourced (a generate function of a scenario's own
# calls it too when it needs one of the variables): gives DEPLOY_SIMULATION_FAIL to the stand-ins of python and pip, and
# with DEPLOY_SIMULATION_WITHOUT_PYTHON=1 takes python and pip off PATH, the stand-ins and those of the image.
function simulation_prepare_commands() {
    local FAIL_PATTERNS
    local -a PATH_DIRS=()

    # An array cannot be exported, the stand-ins get the patterns separated by line breaks (simulate_deploy reads both)
    FAIL_PATTERNS="$(printf '%s\n' "${DEPLOY_SIMULATION_FAIL[@]}")"
    unset DEPLOY_SIMULATION_FAIL
    export DEPLOY_SIMULATION_FAIL="${FAIL_PATTERNS}"

    if [ "${DEPLOY_SIMULATION_WITHOUT_PYTHON:-0}" = "1" ]; then
        IFS=":" read -r -a PATH_DIRS <<< "${PATH}"
        rm -rf "${BASE_PATH}/var/simulation-path"
        simulation_link_commands "${BASE_PATH}/var/simulation-path" "${PATH_DIRS[@]}"
        export PATH="${BASE_PATH}/var/simulation-path"
    fi
}

# simulate_deploy
# Called at the end of the generation of a scenario, in its shell, so the deployment sees the
# variables of deploy-project.sh. A failing deployment does not stop the scenario, the exit
# status is recorded.
function simulate_deploy() {
    local -a SIMULATIONS=(continuous-deploy first-deploy)
    local SIMULATION
    local SIMULATION_DIR
    local STATUS

    if [ -n "${DEPLOY_SIMULATIONS+set}" ]; then
        SIMULATIONS=("${DEPLOY_SIMULATIONS[@]}")
    fi

    for SIMULATION in "${SIMULATIONS[@]}"; do
        # The copy has the same depth below BASE_PATH as the configuration, so the relative paths
        # of the kustomizations still work
        SIMULATION_DIR="${BASE_PATH}/var/deploy-simulation-${SIMULATION}"

        rm -rf "${SIMULATION_DIR}"
        mkdir -p "${SIMULATION_DIR}"
        cp -R "${CONFIGURATION_TARGET_PATH}" "${SIMULATION_DIR}/kubernetes"
        : > "${SIMULATION_DIR}/deploy.log"

        echo ""
        echo "=== Simulated deployment: ${SIMULATION} ==="

        set +e
        (
            set -e

            # The stand-ins get the lists separated by line breaks (an array cannot be exported)
            FAIL_PATTERNS="$(printf '%s\n' "${DEPLOY_SIMULATION_FAIL[@]}")"
            EXISTING_RESOURCES="$(printf '%s\n' "${DEPLOY_SIMULATION_EXISTING_RESOURCES[@]}")"
            EXISTING_PROBES="$(printf '%s\n' "${DEPLOY_SIMULATION_EXISTING_PROBES[@]}")"
            CURL_STATUSES="$(printf '%s\n' "${DEPLOY_SIMULATION_CURL_STATUSES[@]}")"
            unset DEPLOY_SIMULATION_FAIL DEPLOY_SIMULATION_EXISTING_RESOURCES DEPLOY_SIMULATION_EXISTING_PROBES DEPLOY_SIMULATION_CURL_STATUSES

            if [ "${DEPLOY_SIMULATION_WITHOUT_PYTHON:-0}" = "1" ]; then
                simulation_link_commands "${SIMULATION_DIR}/bin" "${DEPLOY_SIMULATION_PATH}/bin"
                export PATH="${SIMULATION_DIR}/bin:${PATH}"
            else
                export PATH="${DEPLOY_SIMULATION_PATH}/bin:${PATH}"
            fi
            export DEPLOY_SIMULATION_DIR="${SIMULATION_DIR}"
            export DEPLOY_SIMULATION_LOG="${SIMULATION_DIR}/deploy.log"
            export DEPLOY_SIMULATION_BASE_PATH="${BASE_PATH}"
            export DEPLOY_SIMULATION_CONFIGURATION_PATH="${SIMULATION_DIR}/kubernetes"
            export DEPLOY_SIMULATION_FAIL="${FAIL_PATTERNS}"
            export DEPLOY_SIMULATION_EXISTING_RESOURCES="${EXISTING_RESOURCES}"
            export DEPLOY_SIMULATION_EXISTING_PROBES="${EXISTING_PROBES}"
            export DEPLOY_SIMULATION_CURL_STATUSES="${CURL_STATUSES}"
            unset FAIL_PATTERNS EXISTING_RESOURCES EXISTING_PROBES CURL_STATUSES

            CONFIGURATION_TARGET_PATH="${SIMULATION_DIR}/kubernetes"

            case "${SIMULATION}" in
                continuous-deploy)
                    export DEPLOY_SIMULATION_ENVIRONMENT="existing"
                    FIRST_DEPLOY="${DEPLOY_SIMULATION_FIRST_DEPLOY-0}"
                    if [ -z "${FIRST_DEPLOY}" ]; then
                        unset FIRST_DEPLOY
                    fi
                    ;;
                first-deploy)
                    export DEPLOY_SIMULATION_ENVIRONMENT="new"
                    FIRST_DEPLOY=1
                    FIRST_DEPLOY_LOAD_DEMO_DATA=0
                    RUNNING_PRODUCTION=0
                    ;;
                first-deploy-with-demo-data)
                    export DEPLOY_SIMULATION_ENVIRONMENT="new"
                    FIRST_DEPLOY=1
                    FIRST_DEPLOY_LOAD_DEMO_DATA=1
                    RUNNING_PRODUCTION=0
                    ;;
                *)
                    echo "Unknown deployment to simulate: ${SIMULATION}"
                    exit 1
                    ;;
            esac

            source "${DEPLOY_TARGET_PATH}/parts/deploy.sh"
        ) 2>&1
        STATUS=$?
        set -e

        echo "exit status: ${STATUS}" >> "${SIMULATION_DIR}/deploy.log"
        echo "exit status: ${STATUS}"
    done
}
