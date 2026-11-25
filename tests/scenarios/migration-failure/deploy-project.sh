#!/bin/bash -e
SCENARIO_NAME="migration-failure"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The migration job fails (the simulated "kubectl wait --for=condition=complete" fails): the
# deployment restores the previous cron, turns the maintenance page off in a running PHP-FPM
# pod, prints the logs of the job and stops before deploying cron and the webserver. In the
# first deployment there is no previous cron nor PHP-FPM pod.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

DEPLOY_SIMULATION_FAIL=("kubectl wait --for=condition=complete job/migrate-application *")

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
