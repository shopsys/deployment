#!/bin/bash -e
SCENARIO_NAME="ttfb-custom-domain"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# Scenario-specific configuration
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEFAULT_CONSUMERS=("email:email_transport:1")

# TTFB probes target DOMAIN_HOSTNAME_2 ("www.example.com/cz") instead of the
# default. The probe paths intentionally exercise four formats:
#   ""              - no path (the domain as it is, including the /cz suffix)
#   "/"             - the domain with a trailing slash
#   "/with-slash"   - path with leading slash
#   "without-slash" - path without leading slash (must be auto-prefixed)
TTFB_PROBES_DOMAIN=DOMAIN_HOSTNAME_2
# the blackbox exporter of the cluster is elsewhere than the probe template says
TTFB_PROBES_PROBER_URL="blackbox-exporter.observability.svc.cluster.local:9115"
declare -A TTFB_PROBES=(
    ["Homepage"]=""
    ["Homepage-with-slash"]="/"
    ["Detail"]="/sample-product"
    ["Category"]="sample-category"
)

case "$1" in
    "merge") run_merge ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
