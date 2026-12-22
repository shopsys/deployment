#!/bin/bash
# Runs deploy/slack-notification.py with a stand-in of the requests module (stand-in/requests.py), nothing is sent.
# Every case checks that the script exits with 0, what it prints, what it sends and that no token is printed.
# Prints a line per case, exits with 1 when a case fails.

TEST_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$(cd "${TEST_DIR}/../../.." && pwd)/deploy/slack-notification.py"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "${WORK_DIR}"' EXIT

SLACK_TOKEN_VALUE="xoxb-test-slack-token-0123456789"
API_TOKEN_VALUE="glpat-test-api-token-0123456789"
FAILED=0

# A repository with two commits for the list of changes
REPOSITORY="${WORK_DIR}/repository"
mkdir -p "${REPOSITORY}"
(
    cd "${REPOSITORY}" \
        && git init -q \
        && git -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m "first change" \
        && git -c user.name=test -c user.email=test@example.com commit -q --allow-empty -m "[ABC-1] second change"
) || { echo "FAIL the test repository cannot be created"; exit 1; }

# check_case <name> <expected output> <expected requests> <variable=value>... -- <argument>...
function check_case() {
    local NAME="${1}" EXPECTED_OUTPUT="${2}" EXPECTED_REQUESTS="${3}"
    local -a VARIABLES=() ARGUMENTS=()
    local OUTPUT REQUESTS STATUS=0 PROBLEMS=""

    shift 3
    while [ "$#" -gt 0 ] && [ "${1}" != "--" ]; do
        VARIABLES+=("${1}")
        shift
    done
    ARGUMENTS=("${@:2}")

    local -a ENVIRONMENT=(
        "PATH=${PATH}" "HOME=${WORK_DIR}" "PYTHONDONTWRITEBYTECODE=1" "PYTHONPATH=${TEST_DIR}/stand-in" "STAND_IN_RECORD=${WORK_DIR}/requests"
        "SLACK_TOKEN=${SLACK_TOKEN_VALUE}" "SLACK_CHANNEL=C0123456789" "API_TOKEN=${API_TOKEN_VALUE}"
        "CI_API_V4_URL=https://gitlab.example.com/api/v4" "CI_PROJECT_ID=42" "CI_JOB_URL=https://gitlab.example.com/myproject/-/jobs/1"
        "CI_COMMIT_SHA=HEAD" "DOMAIN_HOSTNAME_1=www.example.com"
    )
    local VARIABLE INDEX

    # "unset:<name>" leaves the variable out, "<name>=<value>" replaces it
    for VARIABLE in "${VARIABLES[@]}"; do
        for INDEX in "${!ENVIRONMENT[@]}"; do
            if [[ "${ENVIRONMENT[INDEX]}" == "${VARIABLE#unset:}="* || "${ENVIRONMENT[INDEX]}" == "${VARIABLE%%=*}="* ]]; then
                unset "ENVIRONMENT[INDEX]"
            fi
        done

        if [[ "${VARIABLE}" != unset:* ]]; then
            ENVIRONMENT+=("${VARIABLE}")
        fi
    done

    : > "${WORK_DIR}/requests"

    OUTPUT=$(cd "${REPOSITORY}" && env -i "${ENVIRONMENT[@]}" python3 "${SCRIPT}" "${ARGUMENTS[@]}" 2>&1) || STATUS=$?
    REQUESTS=$(cat "${WORK_DIR}/requests")

    if [ "${STATUS}" -ne 0 ]; then
        PROBLEMS+=$'\n'"    exit status ${STATUS}, expected 0"
    fi

    if [ "${OUTPUT}" != "${EXPECTED_OUTPUT}" ]; then
        PROBLEMS+=$'\n'"    output:"$'\n'"${OUTPUT}"$'\n'"    expected:"$'\n'"${EXPECTED_OUTPUT}"
    fi

    if [ "${REQUESTS}" != "${EXPECTED_REQUESTS}" ]; then
        PROBLEMS+=$'\n'"    requests:"$'\n'"${REQUESTS}"$'\n'"    expected:"$'\n'"${EXPECTED_REQUESTS}"
    fi

    if [[ "${OUTPUT}" == *"${SLACK_TOKEN_VALUE}"* || "${OUTPUT}" == *"${API_TOKEN_VALUE}"* ]]; then
        PROBLEMS+=$'\n'"    a token is printed"
    fi

    if [ -n "${PROBLEMS}" ]; then
        echo "FAIL ${NAME}${PROBLEMS}"
        FAILED=1
    else
        echo "PASS ${NAME}"
    fi
}

SLACK_POST="POST https://slack.com/api/chat.postMessage"
GITLAB_GET="GET https://gitlab.example.com/api/v4/projects/42/deployments?environment=production&status=success&sort=desc"
JOB_LINK="<https://gitlab.example.com/myproject/-/jobs/1|View deployment pipeline>"
START_POST="${SLACK_POST} - :in_progress: Deployment to production started.\n :gitlab: ${JOB_LINK}"
STOP_POST="${SLACK_POST} - :warning: Deployment stopped by a check of the configuration, nothing was changed on the cluster.\n Reason:"
LEFT_OUT="The list of changes is left out of the Slack message:"

check_case "start with the list of changes" \
    "" \
    "${START_POST}"$'\n'"${GITLAB_GET}"$'\n'"${SLACK_POST} 1234567890.000100 There are deploying changes:\n• [ABC-1] second change\n" \
    -- start

check_case "start without the list of changes (SLACK_DISABLE_CHANGES)" \
    "" \
    "${START_POST}" \
    SLACK_DISABLE_CHANGES=1 -- start

for VALUE in "" 0 false " No"; do
    check_case "start with the list of changes (SLACK_DISABLE_CHANGES=\"${VALUE}\")" \
        "" \
        "${START_POST}"$'\n'"${GITLAB_GET}"$'\n'"${SLACK_POST} 1234567890.000100 There are deploying changes:\n• [ABC-1] second change\n" \
        SLACK_DISABLE_CHANGES="${VALUE}" -- start
done

check_case "start refused by Slack (ok: false)" \
    "Error: channel_not_found"$'\n'"${LEFT_OUT} there is no start message to reply to" \
    "${START_POST}" \
    STAND_IN_SLACK=not-ok -- start

check_case "start answered by Slack without ts" \
    "${LEFT_OUT} there is no start message to reply to" \
    "${START_POST}" \
    STAND_IN_SLACK=no-ts -- start

check_case "start answered by Slack not with JSON" \
    "Error: Slack answered with the HTTP status 502 and not with JSON"$'\n'"${LEFT_OUT} there is no start message to reply to" \
    "${START_POST}" \
    STAND_IN_SLACK=not-json -- start

check_case "start failing with an exception of requests" \
    "Error: the request to Slack failed (ConnectionError)"$'\n'"${LEFT_OUT} there is no start message to reply to" \
    "${START_POST}" \
    STAND_IN_SLACK=exception -- start

check_case "GitLab API answering 401 with an object" \
    "${LEFT_OUT} the GitLab API answered with the HTTP status 401" \
    "${START_POST}"$'\n'"${GITLAB_GET}" \
    STAND_IN_GITLAB=401-object -- start

check_case "GitLab API answering an empty list" \
    "${LEFT_OUT} the GitLab API returned no successful deployment of the environment production" \
    "${START_POST}"$'\n'"${GITLAB_GET}" \
    STAND_IN_GITLAB=empty-list -- start

check_case "GitLab API failing with an exception of requests" \
    "${LEFT_OUT} the request to the GitLab API failed (ConnectionError)" \
    "${START_POST}"$'\n'"${GITLAB_GET}" \
    STAND_IN_GITLAB=exception -- start

check_case "GitLab API without CI_API_V4_URL" \
    "${LEFT_OUT} CI_API_V4_URL or CI_PROJECT_ID is not set" \
    "${START_POST}" \
    CI_API_V4_URL= -- start

check_case "end" \
    "" \
    "${SLACK_POST} - :white_check_mark: Deployment successfully completed" \
    -- end

check_case "end refused by Slack (ok: false)" \
    "Error: channel_not_found" \
    "${SLACK_POST} - :white_check_mark: Deployment successfully completed" \
    STAND_IN_SLACK=not-ok -- end

check_case "error failing with an exception the script does not expect" \
    "Error: The Slack notification failed: RuntimeError: Unexpected failure with the headers {'content-type': 'application/json; charset=utf-8', 'Authorization': 'Bearer ***'}" \
    "${SLACK_POST} - :x: Deployment ended with error.\n <https://www.example.com|Check your page> and ${JOB_LINK} <!here>" \
    STAND_IN_SLACK=runtime-error -- error

check_case "configuration-error with its reason" \
    "" \
    "${STOP_POST} TTFB_PROBES_ENABLED has to be 1, true or yes, or 0, false or no, \"off\" given\n :gitlab: ${JOB_LINK}" \
    -- configuration-error 'TTFB_PROBES_ENABLED has to be 1, true or yes, or 0, false or no, "off" given'

check_case "configuration-error with a reason Slack would read as markup" \
    "" \
    "${STOP_POST} -n 'quoted' \$HOME &amp;lt;!here&amp;gt; &lt;!here&gt; a &amp; b\n :gitlab: ${JOB_LINK}" \
    -- configuration-error "-n 'quoted' \$HOME &lt;!here&gt; <!here> a & b"

check_case "configuration-error with a reason quoting a token" \
    "" \
    "${STOP_POST} the token *** is refused\n :gitlab: ${JOB_LINK}" \
    -- configuration-error "the token ${SLACK_TOKEN_VALUE} is refused"

check_case "configuration-error without a reason" \
    "" \
    "${STOP_POST} not given\n :gitlab: ${JOB_LINK}" \
    -- configuration-error

check_case "without SLACK_TOKEN" \
    "Error: Missing env variables SLACK_TOKEN or SLACK_CHANNEL" \
    "" \
    unset:SLACK_TOKEN -- start

check_case "without the module requests" \
    "Error: The Python module requests is not installed (pip install requests)" \
    "" \
    PYTHONPATH="${TEST_DIR}/stand-in-missing" -- start

exit "${FAILED}"
