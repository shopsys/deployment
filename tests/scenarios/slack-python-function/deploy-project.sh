#!/bin/bash -e
SCENARIO_NAME="slack-python-function"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Neither python nor pip is on PATH, deploy-project.sh defines them as shell functions (as a project whose image has
# python3 only would): the installation of requests and every notification call the functions, which only record
# their call here, and no warning is printed.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=()

export SLACK_CHANNEL="C0123456789"

function python() {
    printf 'python function of deploy-project.sh: %s %s\n' "${1##*/}" "${*:2}"
}

function pip() {
    printf 'pip function of deploy-project.sh: %s\n' "$*"
}

DEPLOY_SIMULATIONS=(continuous-deploy)
DEPLOY_SIMULATION_WITHOUT_PYTHON=1

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
