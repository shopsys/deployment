#!/bin/bash
# Deploy simulation: runs deploy/parts/deploy.sh of the package with stand-ins of kubectl, curl,
# openssl, sleep and date (bin/) on copies of the generated configuration. The commands the
# deployment would run and the resources it would apply are recorded in
# var/deploy-simulation-<deployment>/deploy.log, which the test runner compares like the
# generated manifests (deploy-<deployment>.log).
#
# Variables a scenario may set (before simulate_deploy is called):
# - DEPLOY_SIMULATIONS: the deployments to simulate, each one of
#     continuous-deploy            FIRST_DEPLOY=0, the project is deployed already
#     first-deploy                 FIRST_DEPLOY=1, the namespace is empty
#     first-deploy-with-demo-data  FIRST_DEPLOY=1 and FIRST_DEPLOY_LOAD_DEMO_DATA=1, the namespace is empty
#   (default: continuous-deploy first-deploy)
# - DEPLOY_SIMULATION_FAIL: glob patterns of the commands that fail, matched against
#   "kubectl <arguments>" or "curl <arguments>" (e.g. "kubectl rollout status *"); a failing wait
#   for the completion of the migration job means the job failed, a failing curl gets 503
# - DEPLOY_SIMULATION_EXISTING_RESOURCES: resources existing in the namespace of a project that is
#   deployed already, as "kubectl get -o name" prints them (e.g. deployment.apps/storefront); the
#   autoscalers whose names start with "consumer" are the autoscalers of the consumers
#   (horizontalpodautoscaler.autoscaling/consumer-order)
# - DEPLOY_SIMULATION_EXISTING_PROBES: Probe objects existing in the namespace of a project that is
#   deployed already, "<name>|<owner>|<job>|<project>|<type>[|<extra>[|<url>]]": created by the
#   package (with its labels) or by other means, with the job name and the project and type labels
#   of the target (e.g. "ttfb-homepage|other|ttfb|myproject|Homepage"), see bin/kubectl
# All are arrays (or strings with an item per line).

DEPLOY_SIMULATION_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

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
            unset DEPLOY_SIMULATION_FAIL DEPLOY_SIMULATION_EXISTING_RESOURCES DEPLOY_SIMULATION_EXISTING_PROBES

            export PATH="${DEPLOY_SIMULATION_PATH}/bin:${PATH}"
            export DEPLOY_SIMULATION_DIR="${SIMULATION_DIR}"
            export DEPLOY_SIMULATION_LOG="${SIMULATION_DIR}/deploy.log"
            export DEPLOY_SIMULATION_BASE_PATH="${BASE_PATH}"
            export DEPLOY_SIMULATION_CONFIGURATION_PATH="${SIMULATION_DIR}/kubernetes"
            export DEPLOY_SIMULATION_FAIL="${FAIL_PATTERNS}"
            export DEPLOY_SIMULATION_EXISTING_RESOURCES="${EXISTING_RESOURCES}"
            export DEPLOY_SIMULATION_EXISTING_PROBES="${EXISTING_PROBES}"
            unset FAIL_PATTERNS EXISTING_RESOURCES EXISTING_PROBES

            CONFIGURATION_TARGET_PATH="${SIMULATION_DIR}/kubernetes"

            case "${SIMULATION}" in
                continuous-deploy)
                    export DEPLOY_SIMULATION_ENVIRONMENT="existing"
                    FIRST_DEPLOY=0
                    ;;
                first-deploy)
                    export DEPLOY_SIMULATION_ENVIRONMENT="new"
                    FIRST_DEPLOY=1
                    FIRST_DEPLOY_LOAD_DEMO_DATA=0
                    ;;
                first-deploy-with-demo-data)
                    export DEPLOY_SIMULATION_ENVIRONMENT="new"
                    FIRST_DEPLOY=1
                    FIRST_DEPLOY_LOAD_DEMO_DATA=1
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
