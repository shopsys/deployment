#!/bin/bash
# Tests normalize_boolean and component_enabled of deploy/functions.sh, and that deploy/parts/deploy.sh refuses an invalid
# value of every switch it reads before it runs a command.
# Prints a line per case, exits with 1 when a case fails.

TESTS_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEPLOY_PATH="${TESTS_PATH}/../deploy"
FAILED=0

unset SLACK_CHANNEL

# check_result <name> <expected> <result>
function check_result() {
    if [ "${3}" = "${2}" ]; then
        echo "PASS ${1}"
    else
        printf 'FAIL %s\n    result:   %q\n    expected: %q\n' "${1}" "${3}" "${2}"
        FAILED=1
    fi
}

# normalized <value|unset> [<default>]
# Prints the switch after normalize_boolean, or what stopped the deployment
function normalized() {
    (
        set -e
        source "${DEPLOY_PATH}/functions.sh"
        SWITCH="${1}"
        if [ "${1}" = "unset" ]; then
            unset SWITCH
        fi
        normalize_boolean "SWITCH" "${@:2}"
        printf '<%s>' "${SWITCH}"
    )
}

for VALUE in 1 true yes TRUE Yes " 1" "true " $'\tyes\r\n'; do
    check_result "$(printf '%q is on' "${VALUE}")" "<1><1><1><true><true>" \
        "$(normalized "${VALUE}")$(normalized "${VALUE}" 0)$(normalized "${VALUE}" 1)$(normalized "${VALUE}" false)$(normalized "${VALUE}" true)"
done

for VALUE in 0 false no False NO " 0" "false " $'\tno\r\n'; do
    check_result "$(printf '%q is off' "${VALUE}")" "<0><0><0><false><false>" \
        "$(normalized "${VALUE}")$(normalized "${VALUE}" 0)$(normalized "${VALUE}" 1)$(normalized "${VALUE}" false)$(normalized "${VALUE}" true)"
done

for VALUE in unset ""; do
    check_result "$(printf '%q is the default' "${VALUE}")" "<><0><1><false><true>" \
        "$(normalized "${VALUE}")$(normalized "${VALUE}" 0)$(normalized "${VALUE}" 1)$(normalized "${VALUE}" false)$(normalized "${VALUE}" true)"
done

for VALUE in " " 2 00 on off "1 1" "t rue" -n '$HOME'; do
    check_result "$(printf '%q is refused' "${VALUE}")" \
        "[ERROR] SWITCH has to be 1, true or yes, or 0, false or no, \"${VALUE}\" given"$'\n'"exit status 1" \
        "$(normalized "${VALUE}" 0 | sed 's/\x1b\[[0-9;]*m//g'; echo "exit status ${PIPESTATUS[0]}")"
done

# component_enabled is called in conditions, where errexit does not apply
check_result "an invalid switch of a component stops in a condition" "1" \
    "$(
        (
            source "${DEPLOY_PATH}/functions.sh"
            STOREFRONT_ENABLED="off"
            if ! component_enabled "STOREFRONT" || component_enabled "STOREFRONT"; then :; fi
            exit 9
        ) > /dev/null 2>&1
        echo "$?"
    )"

# own_part_with <RUNNING_PRODUCTION>
# Sources functions.sh and prints how a part of a project's own, which compares the raw variable, reads it
function own_part_with() {
    (
        set -e
        RUNNING_PRODUCTION="${1}"
        source "${DEPLOY_PATH}/functions.sh"
        if [ ${RUNNING_PRODUCTION} -ne "1" ]; then echo "HTTP auth"; fi
        if [ ${RUNNING_PRODUCTION} -eq "1" ]; then echo "production"; fi
    ) 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
}

for VALUE in 0 false; do
    check_result "a part of the project reads RUNNING_PRODUCTION=${VALUE}" "HTTP auth" "$(own_part_with "${VALUE}")"
done

for VALUE in 1 true; do
    check_result "a part of the project reads RUNNING_PRODUCTION=${VALUE}" "production" "$(own_part_with "${VALUE}")"
done

check_result "functions.sh refuses an invalid RUNNING_PRODUCTION" "[ERROR] RUNNING_PRODUCTION has to be 1, true or yes, or 0, false or no, \"off\" given" "$(own_part_with off)"

check_result "functions.sh leaves RUNNING_PRODUCTION that is not set to assertVariable" "<>" \
    "$(unset RUNNING_PRODUCTION; set -e; source "${DEPLOY_PATH}/functions.sh"; printf '<%s>' "${RUNNING_PRODUCTION}")"

# A copy of deploy.sh in a project does not normalize FIRST_DEPLOY, the guard has to look at what is going to be deployed
for VALUE in 1 true false; do
    check_result "a first deployment is refused in production with the raw FIRST_DEPLOY=${VALUE}" "1" \
        "$(set -e; RUNNING_PRODUCTION=1; source "${DEPLOY_PATH}/functions.sh"; CONFIGURATION_TARGET_PATH=/nonexistent; FIRST_DEPLOY="${VALUE}"; validate_configuration "first-deploy" 2>&1 | grep -c "is not allowed with RUNNING_PRODUCTION=1")"
done

check_result "a first deployment with demo data is refused in production" "1" \
    "$(set -e; RUNNING_PRODUCTION=1; source "${DEPLOY_PATH}/functions.sh"; CONFIGURATION_TARGET_PATH=/nonexistent; validate_configuration "first-deploy-with-demo-data" 2>&1 | grep -c "is not allowed with RUNNING_PRODUCTION=1")"

for VALUE in "" false no; do
    check_result "a part of the project reads FIRST_DEPLOY=\"${VALUE}\" as 0" "0" \
        "$(set -e; FIRST_DEPLOY="${VALUE}"; source "${DEPLOY_PATH}/functions.sh"; echo "${FIRST_DEPLOY}")"
done

# part_with <part> <variable>=<value>...
# Sources the part alone and prints what stopped it, deploy.sh gets to validate_configuration at most and prints the
# kustomization it would deploy
function part_with() {
    (
        set -e
        source "${DEPLOY_PATH}/functions.sh"

        function validate_configuration() { echo "deploys ${1}"; exit 0; }
        function kubectl() { echo "kubectl was called"; }

        for VARIABLE in BASE_PATH CONFIGURATION_TARGET_PATH PROJECT_NAME DOMAIN_HOSTNAME_1 DEPLOY_REGISTER_USER DEPLOY_REGISTER_PASSWORD BASIC_AUTH_PATH DOMAINS; do
            printf -v "${VARIABLE}" "test"
        done
        RUNNING_PRODUCTION=0
        DISPLAY_FINAL_CONFIGURATION=0
        ENABLE_AUTOSCALING=false
        FIRST_DEPLOY=0

        for VARIABLE in "${@:2}"; do
            printf -v "${VARIABLE%%=*}" '%s' "${VARIABLE#*=}"
        done

        source "${DEPLOY_PATH}/parts/${1}"
    ) 2>&1 | sed 's/\x1b\[[0-9;]*m//g'
}

for SWITCH in RUNNING_PRODUCTION DISPLAY_FINAL_CONFIGURATION ENABLE_AUTOSCALING DOWNSCALE_RESOURCE GCLOUD_DEPLOY DISABLE_WEBSITE_RUNNING_CHECK SLACK_DISABLE_CHANGES FIRST_DEPLOY FIRST_DEPLOY_LOAD_DEMO_DATA; do
    check_result "deploy.sh refuses an invalid ${SWITCH}" "[ERROR] ${SWITCH} has to be 1, true or yes, or 0, false or no, \"off\" given" "$(part_with deploy.sh "${SWITCH}=off")"
done

# A project may have its own copies of the other parts, so every part has to check RUNNING_PRODUCTION itself
for PART in domains.sh environment-variables.sh autoscaling.sh probes.sh; do
    check_result "${PART} refuses an invalid RUNNING_PRODUCTION" "[ERROR] RUNNING_PRODUCTION has to be 1, true or yes, or 0, false or no, \"off\" given" \
        "$(part_with "${PART}" RUNNING_PRODUCTION=off ENABLE_AUTOSCALING=true | grep -o '\[ERROR\].*')"
done

for SWITCH in RUNNING_PRODUCTION DISPLAY_FINAL_CONFIGURATION ENABLE_AUTOSCALING; do
    check_result "deploy.sh requires ${SWITCH}" "Variable ${SWITCH} is not set" "$(part_with deploy.sh "${SWITCH}=")"
done

for VALUE in "" 0 false no; do
    check_result "FIRST_DEPLOY=\"${VALUE}\" is a continuous deployment" "deploys continuous-deploy" "$(part_with deploy.sh "FIRST_DEPLOY=${VALUE}" FIRST_DEPLOY_LOAD_DEMO_DATA=1)"
    check_result "FIRST_DEPLOY_LOAD_DEMO_DATA=\"${VALUE}\" loads no demo data" "deploys first-deploy" "$(part_with deploy.sh FIRST_DEPLOY=1 "FIRST_DEPLOY_LOAD_DEMO_DATA=${VALUE}")"
done

for VALUE in 1 true yes; do
    check_result "FIRST_DEPLOY=\"${VALUE}\" is the first deployment" "deploys first-deploy" "$(part_with deploy.sh "FIRST_DEPLOY=${VALUE}")"
    check_result "FIRST_DEPLOY_LOAD_DEMO_DATA=\"${VALUE}\" loads the demo data" "deploys first-deploy-with-demo-data" "$(part_with deploy.sh FIRST_DEPLOY=1 "FIRST_DEPLOY_LOAD_DEMO_DATA=${VALUE}")"
done

check_result "the switches in the other notation give the output of the usual one" "" \
    "$(diff -r "${TESTS_PATH}/scenarios/development-with-cloudflare/expected" "${TESTS_PATH}/scenarios/switches-in-other-notation/expected" 2>&1)"

exit "${FAILED}"
