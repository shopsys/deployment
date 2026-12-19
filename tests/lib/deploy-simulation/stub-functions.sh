#!/bin/bash
# Functions shared by the stand-ins of the deploy simulation (bin/), see simulate-deploy.sh

# simulation_quote_arguments <argument>...
# Prints the arguments separated by spaces, an argument a shell would need to quote is put
# into single quotes, so the recorded command is unambiguous
function simulation_quote_arguments() {
    local SAFE_ARGUMENT='^[A-Za-z0-9_./:=@%+,-]+$'
    local ARGUMENT
    local -a QUOTED=()

    for ARGUMENT in "$@"; do
        if [[ "${ARGUMENT}" =~ ${SAFE_ARGUMENT} ]]; then
            QUOTED+=("${ARGUMENT}")
        else
            QUOTED+=("'${ARGUMENT//\'/\'\\\'\'}'")
        fi
    done

    echo "${QUOTED[*]}"
}

# simulation_sanitize <text>
# Replaces the paths of the test run by placeholders, so the records do not depend on them
function simulation_sanitize() {
    local TEXT="${1}"

    TEXT="${TEXT//"${DEPLOY_SIMULATION_CONFIGURATION_PATH}"/<CONFIGURATION_TARGET_PATH>}"
    TEXT="${TEXT//"${DEPLOY_SIMULATION_BASE_PATH}"/<BASE_PATH>}"

    echo "${TEXT}"
}

# simulation_record <line>
function simulation_record() {
    simulation_sanitize "${1}" >> "${DEPLOY_SIMULATION_LOG}"
}

# simulation_fails <command>
# Succeeds when the command matches one of the glob patterns of DEPLOY_SIMULATION_FAIL
# (separated by line breaks)
function simulation_fails() {
    local PATTERN

    while IFS= read -r PATTERN; do
        # shellcheck disable=SC2053 # the pattern is a glob
        if [ -n "${PATTERN}" ] && [[ "${1}" == ${PATTERN} ]]; then
            return 0
        fi
    done <<< "${DEPLOY_SIMULATION_FAIL:-}"

    return 1
}

# simulation_record_resources <manifests>
# Records the resources of the manifests ("    > <kind>/<name>") and keeps them for the later
# commands of the simulation (applied-resources) and for inspection (applied.yaml)
function simulation_record_resources() {
    local RESOURCES

    RESOURCES=$(printf '%s\n' "${1}" | yq e -N 'select(.kind != null) | .kind + "/" + .metadata.name' -)

    if [ -n "${RESOURCES}" ]; then
        printf '%s\n' "${RESOURCES}" | sed 's|^|    > |' >> "${DEPLOY_SIMULATION_LOG}"
        printf '%s\n' "${RESOURCES}" >> "${DEPLOY_SIMULATION_DIR}/applied-resources"
    fi

    printf -- '---\n%s\n' "${1}" >> "${DEPLOY_SIMULATION_DIR}/applied.yaml"
}

# simulation_applied <kind>/<name>
# Succeeds when the resource exists in the simulated environment: it was deployed before
# (DEPLOY_SIMULATION_ENVIRONMENT=existing) or it was applied by this simulation
function simulation_applied() {
    if [ "${DEPLOY_SIMULATION_ENVIRONMENT}" = "existing" ]; then
        return 0
    fi

    [ -f "${DEPLOY_SIMULATION_DIR}/applied-resources" ] && grep -qxF "${1}" "${DEPLOY_SIMULATION_DIR}/applied-resources"
}

# simulation_note <line>
# Records the line in the log of the simulated deployment, or prints it when there is none: python and pip run also in the
# merge and the generation (see simulation_commands_on_path in simulate-deploy.sh), whose output is compared as output.log
function simulation_note() {
    if [ -n "${DEPLOY_SIMULATION_LOG:-}" ]; then
        simulation_record "${1}"
    else
        simulation_sanitize "${1}"
    fi
}
