#!/bin/bash -e
SCENARIO_NAME="consumer-autoscaling-project-template"
source "$(dirname "$0")/../../lib/scenario-base.sh"

# The project overrides the template of the autoscalers and names them consumer-<name>-hpa.
# The deployed autoscalers are matched by their names in the built configuration, not by the
# names of the generated files: the renamed ones are kept, consumer-order of the former
# (default) template is deleted.
DOMAINS=(DOMAIN_HOSTNAME_1 DOMAIN_HOSTNAME_2)
export RUNNING_PRODUCTION=1
ENABLE_AUTOSCALING=true
ENABLE_CONSUMER_AUTOSCALING=true

declare -A CRON_INSTANCES=(
    ["cron"]='*/5 * * * *'
)

DEPLOY_SIMULATIONS=(continuous-deploy)

DEPLOY_SIMULATION_EXISTING_RESOURCES=(
    "horizontalpodautoscaler.autoscaling/consumer-order-hpa"
    "horizontalpodautoscaler.autoscaling/consumer-idle-hpa"
    "horizontalpodautoscaler.autoscaling/consumer-product-recalculation-hpa"
    "horizontalpodautoscaler.autoscaling/consumer-order"
)

# The template of the project is made from the template of the package, so it follows its changes
function merge_with_project_template() {
    mkdir -p "${BASE_PATH}/orchestration/kubernetes/manifest-templates"
    sed 's/^    name: consumer-{{NAME}}$/    name: consumer-{{NAME}}-hpa/' "${BASE_PATH}/vendor/shopsys/deployment/kubernetes/manifest-templates/consumer-hpa.template.yaml" \
        > "${BASE_PATH}/orchestration/kubernetes/manifest-templates/consumer-hpa.template.yaml"

    run_merge
}

case "$1" in
    "merge") merge_with_project_template ;;
    "generate") run_generate ;;
    *) echo "Usage: $0 merge|generate"; exit 1 ;;
esac
