#!/bin/bash -e

echo -n "Prepare environment variables "

normalize_boolean "RUNNING_PRODUCTION"

if [ ${RUNNING_PRODUCTION} -eq "1" ]; then
    ENVIRONMENT_VARIABLES["MAILER_FORCE_WHITELIST"]=false
else
    ENVIRONMENT_VARIABLES["MAILER_FORCE_WHITELIST"]=true
fi

# Containers receiving the variables (see "Environment variables" in functions.sh): the consumers,
# PHP-FPM, cron and the migration jobs get ENVIRONMENT_VARIABLES, the Storefront (unless it is
# switched off) gets STOREFRONT_ENVIRONMENT_VARIABLES. The containers of the project listed in
# ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS and STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS
# (e.g. an init container added by a patch, see docs/guides/environment-variables.md) follow, also when the Storefront is
# switched off (a manifest that is not deployed is not affected by it).
ENVIRONMENT_VARIABLES_CONTAINERS=()

for CONSUMER_FILE in "${CONFIGURATION_TARGET_PATH}/deployments/"consumer-*.yaml; do
    if [ -f "${CONSUMER_FILE}" ]; then
        ENVIRONMENT_VARIABLES_CONTAINERS+=("deployments/$(basename "${CONSUMER_FILE}"):containers[0]")
    fi
done

ENVIRONMENT_VARIABLES_CONTAINERS+=(
    "deployments/webserver-php-fpm.yaml:containers[0]"
    "deployments/cron.yaml:containers[0]"
    "kustomize/migrate-application/first-deploy/migrate-application.yaml:containers[0]"
    "kustomize/migrate-application/first-deploy-with-demo-data/migrate-application.yaml:containers[0]"
    "kustomize/migrate-application/continuous-deploy/migrate-application.yaml:containers[0]"
)

STOREFRONT_ENVIRONMENT_VARIABLES_CONTAINERS=()

if component_enabled "STOREFRONT"; then
    STOREFRONT_ENVIRONMENT_VARIABLES_CONTAINERS+=("deployments/storefront.yaml:containers[0]")
fi

environment_variables_names ENVIRONMENT_VARIABLES ENVIRONMENT_VARIABLES_NAMES
environment_variables_to_containers ENVIRONMENT_VARIABLES ENVIRONMENT_VARIABLES_NAMES ENVIRONMENT_VARIABLES_CONTAINERS
environment_variables_to_containers ENVIRONMENT_VARIABLES ENVIRONMENT_VARIABLES_NAMES ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS

# Environment of the cron jobs: every value is single-quoted for the shell (a quote in it is written
# as '\'') and the lines of a multi-line value are indented as a part of the YAML block
for ENV_NAME in "${ENVIRONMENT_VARIABLES_NAMES[@]}"; do
    ENV_VALUE="${ENVIRONMENT_VARIABLES[${ENV_NAME}]//\'/\'\\\'\'}"
    ENV_VALUE="${ENV_VALUE//$'\n'/$'\n'        }"
    echo "        export ${ENV_NAME}='${ENV_VALUE}'" >> "${CONFIGURATION_TARGET_PATH}/configmap/cron-env.yaml"
done

# The arrays of the project are unset once processed, kubernetes-variables.sh refuses those that were not
unset ENVIRONMENT_VARIABLES
unset ENVIRONMENT_VARIABLES_NAMES
unset ENVIRONMENT_VARIABLES_CONTAINERS
unset ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS

environment_variables_names STOREFRONT_ENVIRONMENT_VARIABLES STOREFRONT_ENVIRONMENT_VARIABLES_NAMES
environment_variables_to_containers STOREFRONT_ENVIRONMENT_VARIABLES STOREFRONT_ENVIRONMENT_VARIABLES_NAMES STOREFRONT_ENVIRONMENT_VARIABLES_CONTAINERS
environment_variables_to_containers STOREFRONT_ENVIRONMENT_VARIABLES STOREFRONT_ENVIRONMENT_VARIABLES_NAMES STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS

# Position of the next variable of the Storefront container, the variables of the domains follow
ITERATOR=${#STOREFRONT_ENVIRONMENT_VARIABLES_NAMES[@]}

unset STOREFRONT_ENVIRONMENT_VARIABLES
unset STOREFRONT_ENVIRONMENT_VARIABLES_NAMES
unset STOREFRONT_ENVIRONMENT_VARIABLES_CONTAINERS
unset STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS

find ${CONFIGURATION_TARGET_PATH} -type f | xargs sed -i  's/nullPlaceholder//' # Remove nullPlaceholder from deployment files

# Add domains configuration to storefront container
STOREFRONT_DOMAIN_VARIABLES=()

for DOMAIN in ${DOMAINS[@]}; do
    BASENAME=${!DOMAIN}

    STOREFRONT_DOMAIN_VARIABLES+=(
        "${DOMAIN}=https://${BASENAME}/"
        "${DOMAIN/DOMAIN_HOSTNAME/PUBLIC_GRAPHQL_ENDPOINT_HOSTNAME}=https://${BASENAME}/graphql/"
    )
done

STOREFRONT_DOMAIN_VARIABLES+=("INTERNAL_ENDPOINT=http://webserver-php-fpm:8080/")

if component_enabled "STOREFRONT"; then
    write_environment_variables "${CONFIGURATION_TARGET_PATH}/deployments/storefront.yaml" "containers[0]" "${ITERATOR}" "${STOREFRONT_DOMAIN_VARIABLES[@]}"
fi

# ITERATOR ends at the position of INTERNAL_ENDPOINT as before, for deploy-project.sh scripts using it
ITERATOR=$(( ITERATOR + ${#STOREFRONT_DOMAIN_VARIABLES[@]} - 1 ))

unset STOREFRONT_DOMAIN_VARIABLES

echo -e "[${GREEN}OK${NO_COLOR}]"
