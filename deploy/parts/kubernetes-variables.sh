#!/bin/bash -e

echo -n "Prepare Kubernetes variables "

assertVariable "RUNNING_PRODUCTION"
assertVariable "CONFIGURATION_TARGET_PATH"
assertVariable "S3_ENDPOINT"
assertVariable "PROJECT_NAME"

# environment-variables.sh unsets the arrays once it gives the variables to the containers, an array
# still set was defined after it or the part was replaced by a copy not knowing the arrays
for EXTRA_CONTAINERS_ARRAY in ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS; do
    declare -n EXTRA_CONTAINERS="${EXTRA_CONTAINERS_ARRAY}"

    if [ "${#EXTRA_CONTAINERS[@]}" -gt 0 ]; then
        echo -e "[${RED}ERROR${NO_COLOR}] ${EXTRA_CONTAINERS_ARRAY} was not processed, define it before deploy/parts/environment-variables.sh of the package is loaded"
        exit 1
    fi

    unset -n EXTRA_CONTAINERS
done

unset EXTRA_CONTAINERS_ARRAY

# Images of the services deployed by the package (<variable>=<default image>). A project sets the
# variable in deploy-project.sh or as a CI/CD variable to deploy another version (see docs/guides/components.md).
for IMAGE_DEFAULT in \
    "NGINX_VERSION=nginx:1.31-alpine" \
    "REDIS_VERSION=redis:7.4-alpine" \
    "REDIS_EXPORTER_VERSION=oliver006/redis_exporter" \
    "RABBITMQ_VERSION=rabbitmq:4.1-management-alpine" \
    "GOTENBERG_VERSION=gotenberg/gotenberg:8"
do
    IMAGE_VARIABLE="${IMAGE_DEFAULT%%=*}"

    if [ -z "${!IMAGE_VARIABLE}" ]; then
        printf -v "${IMAGE_VARIABLE}" '%s' "${IMAGE_DEFAULT#*=}"
    fi

    VARS+=("${IMAGE_VARIABLE}")
done

unset IMAGE_DEFAULT IMAGE_VARIABLE

if [ -z ${ADMIN_URL} ]; then
  ADMIN_URL='admin'
fi

VARS+=(ADMIN_URL)

if [[ $PROJECT_NAME != *"-"* ]]; then
    echo -e "[${RED}ERROR${NO_COLOR}] PROJECT_NAME must contain a dash to separate project and environment"
    exit 1
fi

projectNameSplit=(${PROJECT_NAME//-/ })
NAME_OF_PROJECT=${projectNameSplit[0]}
PROJECT_ENVIRONMENT=${projectNameSplit[1]}

VARS+=(NAME_OF_PROJECT)
VARS+=(PROJECT_ENVIRONMENT)

DOMAINS_URLS_FILEPATH="$(find_file "${CONFIG_DIRECTORY%/}" "domains_urls")"

VARS+=(DOMAINS_URLS_FILEPATH)

CONFIG_PREFIX="${CONFIG_DIRECTORY%/}/"
DOMAINS_URLS_FILENAME=${DOMAINS_URLS_FILEPATH#"$CONFIG_PREFIX"}

VARS+=(DOMAINS_URLS_FILENAME)

VARS+=(S3_ENDPOINT)

FILES=$( find $CONFIGURATION_TARGET_PATH -type f )
for FILE in $FILES; do
    for VAR in ${VARS[@]}; do
        assertVariable $VAR
        sed -i "s|{{$VAR}}|${!VAR}|g" "$FILE"
    done
done
unset FILES
unset VARS

# Messages printed once the part is done
KUBERNETES_VARIABLES_MESSAGES=()

# Resources of the package that are not deployed (<kind>/<name>), the patches of the project
# patching them are not applied
NOT_DEPLOYED_RESOURCES=()

# Components switched off (see "Components that can be switched off" in functions.sh): their
# manifests are removed from the kustomizations, also from overridden ones. The manifests stay in
# place, so scripts of projects editing them keep working. A kustomization that still deploys a
# resource of the component (e.g. listing it under another path) stops the deployment in deploy.sh.
for COMPONENT in "${SWITCHABLE_COMPONENTS[@]}"; do
    if ! component_enabled "${COMPONENT}"; then
        for COMPONENT_MANIFEST in $(component_manifests "${COMPONENT}"); do
            for PROJECT_KUSTOMIZATION in "${PROJECT_KUSTOMIZATIONS[@]}"; do
                kustomization_remove_resource "${PROJECT_KUSTOMIZATION}" "${COMPONENT_MANIFEST}"
            done
        done

        NOT_DEPLOYED_RESOURCES+=($(component_resources "${COMPONENT}"))
    fi
done

unset COMPONENT COMPONENT_MANIFEST

# USING_STOREFRONT of the former deployment (devops/kubernetes-deployment) is set by older projects
if [ -n "${USING_STOREFRONT:-}" ]; then
    if [ "${USING_STOREFRONT}" = "false" ] && component_enabled "STOREFRONT"; then
        KUBERNETES_VARIABLES_MESSAGES+=("[${YELLOW}WARNING${NO_COLOR}] USING_STOREFRONT is not used anymore, the Storefront is deployed. Set STOREFRONT_ENABLED=0 to deploy without it and remove USING_STOREFRONT.")
    else
        KUBERNETES_VARIABLES_MESSAGES+=("[${YELLOW}WARNING${NO_COLOR}] USING_STOREFRONT is not used anymore, remove it (STOREFRONT_ENABLED=0 switches the Storefront off).")
    fi
fi

# The RabbitMQ management Ingress gets its hostname from deploy/parts/domain-rabbitmq-management.sh.
# Without the part it would be applied without a hostname, i.e. as a catch-all of the ingress class
# publishing the management, so the management is not published at all. An Ingress without a
# hostname that the deployment cannot remove (e.g. listed under another path by an overridden
# kustomization) stops the deployment in deploy.sh.
if kustomization_has_resource "webserver" "ingress/ingress-rabbitmq.yaml" \
    && [ "$(yq e '.spec.rules[0].host == null' "${CONFIGURATION_TARGET_PATH}/ingress/ingress-rabbitmq.yaml")" = "true" ]
then
    kustomization_remove_resource "webserver" "ingress/ingress-rabbitmq.yaml"
    NOT_DEPLOYED_RESOURCES+=("Ingress/rabbitmq-domain")
    KUBERNETES_VARIABLES_MESSAGES+=("    The RabbitMQ management is not published, its Ingress has no hostname: source deploy/parts/domain-rabbitmq-management.sh before deploy/parts/kubernetes-variables.sh to publish it")
fi

# Patches and additional resources of the project (see docs/guides/customizing-manifests.md): every manifest placed into
# orchestration/kubernetes/patches/<directory>/ is added to the patches (strategic merge patches)
# and every manifest placed into orchestration/kubernetes/resources/<directory>/ to the resources
# of the kustomization the directory is named after, in alphabetical order with the manifests of
# migrate-application/ first. Their placeholders are already replaced above. A patch of resources
# that are not deployed (a switched off component) is not applied, kustomize would fail on it.
assert_project_kustomize_files "patches"
assert_project_kustomize_files "resources"

PROJECT_CHANGED_KUSTOMIZATIONS=()

for PROJECT_KUSTOMIZATION in "${PROJECT_KUSTOMIZATIONS[@]}"; do
    for PROJECT_FILES_KIND in resources patches; do
        for PROJECT_FILES_DIRECTORY in $(project_kustomize_directories "${PROJECT_KUSTOMIZATION}"); do
            while IFS= read -r -d '' PROJECT_FILEPATH; do
                if [ "${PROJECT_FILES_KIND}" = "patches" ] && [ "${#NOT_DEPLOYED_RESOURCES[@]}" -gt 0 ] \
                    && project_patch_not_deployed "${PROJECT_FILEPATH}" "${NOT_DEPLOYED_RESOURCES[@]}"
                then
                    PROJECT_FILE_MESSAGE="    orchestration/kubernetes/patches/${PROJECT_FILES_DIRECTORY}/$(basename "${PROJECT_FILEPATH}") is not applied, it patches resources that are not deployed: ${PROJECT_PATCH_TARGETS// /, }"

                    if ! containsElement "${PROJECT_FILE_MESSAGE}" "${KUBERNETES_VARIABLES_MESSAGES[@]}"; then
                        KUBERNETES_VARIABLES_MESSAGES+=("${PROJECT_FILE_MESSAGE}")
                    fi

                    continue
                fi

                kustomization_add "${PROJECT_KUSTOMIZATION}" "${PROJECT_FILES_KIND}" "${PROJECT_FILES_KIND}/${PROJECT_FILES_DIRECTORY}/$(basename "${PROJECT_FILEPATH}")"

                if ! containsElement "${PROJECT_KUSTOMIZATION}" "${PROJECT_CHANGED_KUSTOMIZATIONS[@]}"; then
                    PROJECT_CHANGED_KUSTOMIZATIONS+=("${PROJECT_KUSTOMIZATION}")
                fi
            done < <(list_project_kustomize_files "${PROJECT_FILES_KIND}" "${PROJECT_FILES_DIRECTORY}")
        done
    done
done

# The changed kustomizations are built right away, so a patch whose target does not exist or an
# invalid manifest fails the deployment before anything is applied
for PROJECT_KUSTOMIZATION in "${PROJECT_CHANGED_KUSTOMIZATIONS[@]}"; do
    assert_kustomization_builds "${PROJECT_KUSTOMIZATION}"
done

if containsElement "webserver" "${PROJECT_CHANGED_KUSTOMIZATIONS[@]}"; then
    assert_first_container_kept "webserver" "webserver-php-fpm"
fi

if containsElement "cron" "${PROJECT_CHANGED_KUSTOMIZATIONS[@]}"; then
    assert_first_container_kept "cron" "cron"
fi

unset PROJECT_CHANGED_KUSTOMIZATIONS PROJECT_KUSTOMIZATION PROJECT_FILES_KIND PROJECT_FILES_DIRECTORY PROJECT_FILEPATH PROJECT_FILE_MESSAGE NOT_DEPLOYED_RESOURCES

echo -e "[${GREEN}OK${NO_COLOR}]"

for KUBERNETES_VARIABLES_MESSAGE in "${KUBERNETES_VARIABLES_MESSAGES[@]}"; do
    echo -e "${KUBERNETES_VARIABLES_MESSAGE}"
done

unset KUBERNETES_VARIABLES_MESSAGES KUBERNETES_VARIABLES_MESSAGE
