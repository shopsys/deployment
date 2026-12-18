#!/bin/bash -e
SCENARIO_NAME="consumers-invalid-transport-or-queue"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The transports end up in the shell command of the consumer and the queues in the label selector of
# the autoscaler metric. The declaration is validated with the autoscaling disabled as well.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
