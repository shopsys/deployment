#!/bin/bash -e

echo -n "Prepare Autoscaling "

assertVariable "BASE_PATH"
assertVariable "CONFIGURATION_TARGET_PATH"

normalize_boolean "ENABLE_AUTOSCALING" false

if [ ${ENABLE_AUTOSCALING} = true ]; then
    normalize_boolean "RUNNING_PRODUCTION"
    assertVariable "RUNNING_PRODUCTION"

    if [ -z ${MIN_PHP_FPM_REPLICAS} ]; then
        MIN_PHP_FPM_REPLICAS=2
    fi

    if [ -z ${MAX_PHP_FPM_REPLICAS} ]; then
        MAX_PHP_FPM_REPLICAS=3
    fi

    if [ -z ${MIN_STOREFRONT_REPLICAS} ]; then
        MIN_STOREFRONT_REPLICAS=2
    fi

    if [ -z ${MAX_STOREFRONT_REPLICAS} ]; then
        MAX_STOREFRONT_REPLICAS=3
    fi

    if [ ${RUNNING_PRODUCTION} -eq "0" ]; then
        MIN_PHP_FPM_REPLICAS=2
        MAX_PHP_FPM_REPLICAS=2
        MIN_STOREFRONT_REPLICAS=2
        MAX_STOREFRONT_REPLICAS=2
    fi

    yq e -i ".spec.minReplicas=${MIN_PHP_FPM_REPLICAS}" "${CONFIGURATION_TARGET_PATH}/horizontalPodAutoscaler.yaml"
    yq e -i ".spec.maxReplicas=${MAX_PHP_FPM_REPLICAS}" "${CONFIGURATION_TARGET_PATH}/horizontalPodAutoscaler.yaml"
    # Applied replicas would reset the number of pods the autoscaler set on every deployment
    yq e -i 'del(.spec.replicas)' "${CONFIGURATION_TARGET_PATH}/deployments/webserver-php-fpm.yaml"
    kustomization_add "webserver" "resources" "horizontalPodAutoscaler.yaml"

    # The autoscaler of a switched off Storefront is not applied (the file stays for project scripts)
    if component_enabled "STOREFRONT"; then
        yq e -i ".spec.minReplicas=${MIN_STOREFRONT_REPLICAS}" "${CONFIGURATION_TARGET_PATH}/horizontalStorefrontAutoscaler.yaml"
        yq e -i ".spec.maxReplicas=${MAX_STOREFRONT_REPLICAS}" "${CONFIGURATION_TARGET_PATH}/horizontalStorefrontAutoscaler.yaml"
        yq e -i 'del(.spec.replicas)' "${CONFIGURATION_TARGET_PATH}/deployments/storefront.yaml"
        kustomization_add "webserver" "resources" "horizontalStorefrontAutoscaler.yaml"
    fi
fi


echo -e "[${GREEN}OK${NO_COLOR}]"
