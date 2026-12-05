#!/bin/bash -e

echo -n "Prepare RabbitMQ management domain "

assertVariable "CONFIGURATION_TARGET_PATH"
assertVariable "DOMAIN_HOSTNAME_1"

if [ -z "${RABBITMQ_DOMAIN_HOSTNAME}" ]; then
    RABBITMQ_DOMAIN_HOSTNAME="rabbitmq.${DOMAIN_HOSTNAME_1%%/*}"
fi

if [ "${GATEWAY_API_ENABLED}" = "1" ]; then
    # IP ranges allowed to access the RabbitMQ management
    RABBITMQ_IP_WHITELIST=$(normalize_list "${RABBITMQ_IP_WHITELIST:-}")
    assert_ip_list "RABBITMQ_IP_WHITELIST" "${RABBITMQ_IP_WHITELIST}"

    # The RabbitMQ ingress is a part of the default webserver kustomization
    yq e -i 'del(.resources[] | select(. == "../../ingress/ingress-rabbitmq.yaml"))' "${CONFIGURATION_TARGET_PATH}/kustomize/webserver/kustomization.yaml"

    if [ -n "${GATEWAY_PUBLISHED_HOSTNAMES[${RABBITMQ_DOMAIN_HOSTNAME}]:-}" ]; then
        echo -e "[${RED}ERROR${NO_COLOR}] The RabbitMQ management hostname \"${RABBITMQ_DOMAIN_HOSTNAME}\" is already used by the project"
        exit 1
    fi

    gateway_publish_hostname "${RABBITMQ_DOMAIN_HOSTNAME}"
    gateway_render_route ".http-route-rabbitmq.yaml" "rabbitmq-domain" "${RABBITMQ_IP_WHITELIST}" "HOSTNAME=${RABBITMQ_DOMAIN_HOSTNAME}"
else
    yq e -i ".spec.rules[0].host=\"${RABBITMQ_DOMAIN_HOSTNAME}\"" "${CONFIGURATION_TARGET_PATH}/ingress/ingress-rabbitmq.yaml"
    yq e -i ".spec.tls[0].hosts[0] = \"${RABBITMQ_DOMAIN_HOSTNAME}\"" "${CONFIGURATION_TARGET_PATH}/ingress/ingress-rabbitmq.yaml"

    if [ -n "${RABBITMQ_IP_WHITELIST}" ]; then
        yq e -i ".metadata.annotations.\"nginx.ingress.kubernetes.io/whitelist-source-range\"=\"${RABBITMQ_IP_WHITELIST}\"" "${CONFIGURATION_TARGET_PATH}/ingress/ingress-rabbitmq.yaml"
    fi
fi

echo -e "[${GREEN}OK${NO_COLOR}]"
