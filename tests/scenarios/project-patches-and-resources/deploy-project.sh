#!/bin/bash -e
SCENARIO_NAME="project-patches-and-resources"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Project patching manifests of the package and adding its own manifests to the kustomizations
# (see orchestration/kubernetes/patches/ and orchestration/kubernetes/resources/ of the scenario):
# - patches/webserver/: init containers generating the error pages and downloading the GeoIP
#   database, resources of the php-fpm container (.yml), a volume mounted into the webserver
#   container and an init container of the Storefront,
# - patches/cron/: resources of the cron container,
# - patches/migrate-application/: resources of the migration job in all the migrate-application
#   kustomizations, patches/migrate-application/first-deploy-with-demo-data/ overrides them for
#   that kustomization only,
# - resources/migrate-application/ and resources/webserver/: additional manifests,
# - patches/webserver/.disabled-replicas.yaml is ignored, as it starts with a dot.
# The init containers get the environment variables declared below. The consumer is added to the
# migrate-application kustomizations during the merge, before kubernetes-variables.sh adds the
# patches and resources to them.
DOMAINS=(DOMAIN_HOSTNAME_1)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

# "479411e7" has to stay a string, an empty value is skipped
ENVIRONMENT_VARIABLES["GEOIP_ACCOUNT_ID"]="479411e7"
ENVIRONMENT_VARIABLES["GEOIP_LICENSE_KEY"]="test-geoip-license-key"
ENVIRONMENT_VARIABLES["GEOIP_PROXY"]=""

STOREFRONT_ENVIRONMENT_VARIABLES["GTM_ID"]="GTM-TEST"
STOREFRONT_ENVIRONMENT_VARIABLES["SERVER_TIMING"]="true"

# All the variables, except MAILER_DSN defined by the patch itself
ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
    "patches/webserver/grunt-init-container.yaml:grunt"
    "patches/webserver/geoip-init-container.yaml:download-geoip-database:GEOIP_ACCOUNT_ID,GEOIP_LICENSE_KEY,GEOIP_PROXY"
)

STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
    "patches/webserver/storefront-translations-init-container.yaml:download-translations"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
