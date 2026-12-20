#!/bin/bash -e
SCENARIO_NAME="overridden-manifests-env"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Project overriding the manifests the package writes the environment variables to
# (see orchestration/kubernetes/deployments/ of the scenario):
# - webserver-php-fpm.yaml defines an env of its own in the PHP-FPM container, and keeps its own
#   probes (those of an earlier version of the package): the probes of the package are not added,
# - cron.yaml renames the cron container,
# - storefront.yaml defines more variables in the Storefront container than the project has
#   Storefront variables.
# The package writes the variables to the first container, to the env positions from 0 on,
# replacing what is there, as it always did.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

STOREFRONT_ENVIRONMENT_VARIABLES["SF_ONE"]="one"
STOREFRONT_ENVIRONMENT_VARIABLES["SF_TWO"]="two"

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
