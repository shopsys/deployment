#!/bin/bash

assertVariable "BASE_PATH"
assertVariable "CONFIGURATION_TARGET_PATH"
assertVariable "FIRST_DEPLOY"
assertVariable "DISPLAY_FINAL_CONFIGURATION"
assertVariable "PROJECT_NAME"
assertVariable "DOMAIN_HOSTNAME_1"

assertVariable "DEPLOY_REGISTER_USER"
assertVariable "DEPLOY_REGISTER_PASSWORD"

assertVariable "BASIC_AUTH_PATH"
assertVariable "ENABLE_AUTOSCALING"
assertVariable "RUNNING_PRODUCTION"
FIRST_DEPLOY_LOAD_DEMO_DATA=${FIRST_DEPLOY_LOAD_DEMO_DATA:-0}

if [ $FIRST_DEPLOY -eq "0" ]; then
    KUSTOMIZE_FOLDER="continuous-deploy"
else
    KUSTOMIZE_FOLDER="first-deploy"
    if [ ${FIRST_DEPLOY_LOAD_DEMO_DATA} -eq "1" ]; then
        KUSTOMIZE_FOLDER="first-deploy-with-demo-data"
    fi
fi

# Stops the deployment before anything is deployed when the configuration cannot be deployed
validate_configuration "${KUSTOMIZE_FOLDER}"

echo "Prepare namespace to run project:"

slack_notification "start"

echo -n "    Create namespace "
runCommand "SKIP" "kubectl create namespace ${PROJECT_NAME}"

echo -n "    Delete secret for docker registry "
runCommand "SKIP" "kubectl delete secret dockerregistry -n ${PROJECT_NAME}"

echo -n "    Create new secret for docker registry "
if [ "${GCLOUD_DEPLOY}" = "true" ]; then
    runCommand "ERROR" "kubectl create secret docker-registry dockerregistry --docker-server=eu.gcr.io --docker-username _json_key --docker-email ${GCLOUD_CONTAINER_REGISTRY_EMAIL} --docker-password='${GCLOUD_CONTAINER_REGISTRY_ACCOUNT}' -n ${PROJECT_NAME}"
else
    runCommand "ERROR" "kubectl create secret docker-registry dockerregistry --docker-server=${CI_REGISTRY} --docker-username=${DEPLOY_REGISTER_USER} --docker-password=${DEPLOY_REGISTER_PASSWORD} -n ${PROJECT_NAME}"
fi

if [ ${RUNNING_PRODUCTION} -eq "0" ] || [ ${#FORCE_HTTP_AUTH_IN_PRODUCTION[@]} -ne "0" ]; then
    echo -n "    Create or update secret for http auth "
    runCommand "ERROR" "kubectl create secret generic http-auth --from-file=auth=${BASIC_AUTH_PATH} -n ${PROJECT_NAME} --dry-run -o yaml | kubectl apply -f -"
fi

IS_FE_API_SECRET_GENERATED=$(kubectl -n ${PROJECT_NAME} describe secrets/fe-api-keys > /dev/null 2>&1)$? || true

if [ "${IS_FE_API_SECRET_GENERATED}" -ne "0" ]; then
    echo -n "    Create Private Key for FE API "
    runCommand "ERROR" "openssl genrsa -out \"${BASE_PATH}/var/private.key\""
    echo -n "    Create Public Key for FE API "
    runCommand "ERROR" "openssl rsa -in \"${BASE_PATH}/var/private.key\" -pubout -out \"${BASE_PATH}/var/public.key\""
    echo -n "    Create secret with generated keys for FE API "
    runCommand "ERROR" "kubectl create secret generic fe-api-keys --from-file=private.key=\"${BASE_PATH}/var/private.key\" --from-file=public.key=\"${BASE_PATH}/var/public.key\" -n ${PROJECT_NAME}"
fi

if [ "${RUNNING_PRODUCTION}" -eq "0" ] || [ "${DOWNSCALE_RESOURCE:-0}" -eq "1" ]; then
    echo -n "    Replace pods CPU requests to minimum (for Devel cluster only) "

    if component_enabled "STOREFRONT"; then
        yq e -i '.spec.template.spec.containers[0].resources.requests.cpu = "0.01"' "${CONFIGURATION_TARGET_PATH}/deployments/storefront.yaml"
    fi
    yq e -i '.spec.template.spec.containers[0].resources.requests.cpu = "0.01"' "${CONFIGURATION_TARGET_PATH}/deployments/webserver-php-fpm.yaml"
    yq e -i '.spec.template.spec.containers[1].resources.requests.cpu = "0.01"' "${CONFIGURATION_TARGET_PATH}/deployments/webserver-php-fpm.yaml"
    yq e -i '.spec.template.spec.containers[1].resources.requests.cpu = "0.01"' "${CONFIGURATION_TARGET_PATH}/deployments/redis.yaml"
    if component_enabled "RABBITMQ"; then
        yq e -i '.spec.template.spec.containers[0].resources.requests.cpu = "0.01"' "${CONFIGURATION_TARGET_PATH}/deployments/rabbitmq.yaml"
    fi

    yq e -i '.spec.template.spec.containers[0].resources.requests.memory = "100Mi"' "${CONFIGURATION_TARGET_PATH}/deployments/webserver-php-fpm.yaml"
    yq e -i '.spec.template.spec.containers[1].resources.requests.memory = "100Mi"' "${CONFIGURATION_TARGET_PATH}/deployments/redis.yaml"

    echo -e "[${GREEN}OK${NO_COLOR}]"
else
    # STOREFRONT_CPU_REQUEST of a switched off Storefront is ignored
    if [ -v PHP_FPM_CPU_REQUEST ] || { [ -v STOREFRONT_CPU_REQUEST ] && component_enabled "STOREFRONT"; }; then
        echo -n "    Replace pods CPU requests "

        if [ -v PHP_FPM_CPU_REQUEST ]; then
            yq e -i ".spec.template.spec.containers[0].resources.requests.cpu = \"${PHP_FPM_CPU_REQUEST}\"" "${CONFIGURATION_TARGET_PATH}/deployments/webserver-php-fpm.yaml"
        fi

        if [ -v STOREFRONT_CPU_REQUEST ] && component_enabled "STOREFRONT"; then
            yq e -i ".spec.template.spec.containers[0].resources.requests.cpu = \"${STOREFRONT_CPU_REQUEST}\"" "${CONFIGURATION_TARGET_PATH}/deployments/storefront.yaml"
        fi

        echo -e "[${GREEN}OK${NO_COLOR}]"
    fi
fi

# The namespace exists by now. Needs list and delete permissions on horizontalpodautoscalers, as the cleanup before the apply of the configuration does
if [ -f "${BASE_PATH}/deploy/consumers.yaml" ]; then
    echo -n "Check Horizontal pod autoscalers of consumers "
    runCommand "ERROR" "check_consumer_hpas"
fi

# The TTFB probes are checked in the environment they are deployed to (see parts/probes.sh). When probes are deployed, a cluster that would
# refuse them or a probe that would not keep its series when taken over stops the deployment here, before the crons are locked. When
# none is generated, the check only reports the probes that are going to be deleted, and a cluster without the Probe CRD or an account
# without the permissions does not stop the deployment.
if [ "${TTFB_PROBES_MANAGED:-0}" = "1" ]; then
    echo -n "Check TTFB probes "
    if TTFB_PROBES_REPORT=$(check_ttfb_probes 2>&1); then
        echo -e "[${GREEN}OK${NO_COLOR}]"
        if [ -n "${TTFB_PROBES_REPORT}" ]; then
            echo "${TTFB_PROBES_REPORT}"
        fi
    elif [ "${#TTFB_PROBE_NAMES[@]}" -gt 0 ]; then
        echo -e "[${RED}ERROR${NO_COLOR}]"
        echo ""
        echo "${TTFB_PROBES_REPORT}"
        slack_notification "error"
        exit 1
    else
        # no probe is deployed, so a cluster that does not know the probes is not a reason to stop
        echo -e "[${YELLOW}SKIP${NO_COLOR}]"
        echo "${TTFB_PROBES_REPORT}"
    fi
    unset TTFB_PROBES_REPORT
fi

DEPLOYED_CRON_POD=$(ready_pod_name "cron") || true

if [[ -n ${DEPLOYED_CRON_POD} ]]; then
    echo -n "Lock crons to prevent run next iteration "
    runCommand "ERROR" "kubectl exec -t --namespace=${PROJECT_NAME} ${DEPLOYED_CRON_POD} -- bash -c \"./phing -S cron-lock > /dev/null 2>&1 & disown\""

    echo -n "Waiting until all cron instances are done "
    runCommand "ERROR" "kubectl exec --namespace=${PROJECT_NAME} ${DEPLOYED_CRON_POD} -- ./phing -S cron-watch"
fi

echo "Migrate Application (database migrations, elasticsearch migrations, ...):"

echo -n "    Delete previous migration pod "
runCommand "SKIP" "kubectl delete job/migrate-application --namespace=${PROJECT_NAME}"

if [ $DISPLAY_FINAL_CONFIGURATION -eq "1" ]; then
    echo -n "    Show configuration "
    runCommand "ERROR" "kustomize build --load-restrictor LoadRestrictionsNone \"${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/${KUSTOMIZE_FOLDER}\""

    echo ""
    echo -e "section_start:`date +%s`:migrate_application_section\r\e[0K Configuration"
    echo "${LAST_COMMAND_OUTPUT}"
    echo -e "section_end:`date +%s`:migrate_application_section\r\e[0K"
    echo ""
fi

# kubectl apply does not prune, the autoscalers of consumers no longer autoscaled would stay in the namespace and fight the static replicas.
# They are deleted right before the apply, which sets the static replicas again. Only projects declaring consumers in consumers.yaml are cleaned up
if [ -f "${BASE_PATH}/deploy/consumers.yaml" ]; then
    echo -n "    Delete Horizontal pod autoscalers of consumers no longer autoscaled "
    runCommand "ERROR" "delete_stale_consumer_hpas"
fi

echo -n "    Apply configuration "
runCommand "ERROR" "kustomize build --load-restrictor LoadRestrictionsNone \"${CONFIGURATION_TARGET_PATH}/kustomize/migrate-application/${KUSTOMIZE_FOLDER}\" | kubectl apply -f -"

echo -n "    Waiting for migrate application "

MIGRATION_COMPLETE_EXIT_CODE=1
MIGRATION_FAILED_EXIT_CODE=1

while [[ ${MIGRATION_COMPLETE_EXIT_CODE} -eq 1 ]] && [[ ${MIGRATION_FAILED_EXIT_CODE} -eq 1 ]]; do
    sleep 5
    MIGRATION_FAILED_EXIT_CODE=$(kubectl wait --for=condition=failed job/migrate-application --timeout=0 --namespace=${PROJECT_NAME} > /dev/null 2>&1)$? || true
    MIGRATION_COMPLETE_EXIT_CODE=$(kubectl wait --for=condition=complete job/migrate-application --timeout=0 --namespace=${PROJECT_NAME} > /dev/null 2>&1)$? || true
done

if [ ${MIGRATION_COMPLETE_EXIT_CODE} -eq 1 ]; then
    echo -e "[${RED}ERROR${NO_COLOR}]"

    echo -n "Restore previous cron container "
    runCommand "SKIP" "kubectl delete pod --namespace=${PROJECT_NAME} ${DEPLOYED_CRON_POD}"

    RUNNING_WEBSERVER_PHP_FPM_POD=$(ready_pod_name "webserver-php-fpm")

    echo -n "Disable Maintenance page if exists "
    runCommand "SKIP" "kubectl exec ${RUNNING_WEBSERVER_PHP_FPM_POD} --namespace=${PROJECT_NAME} -- ./phing maintenance-off"

    echo ""
    echo -e "section_start:`date +%s`:migrate_application_logs_section\r\e[0KLogs from migration application"
    kubectl logs job/migrate-application --namespace=${PROJECT_NAME}
    echo -e "section_end:`date +%s`:migrate_application_logs_section\r\e[0K"
    slack_notification "error"
    exit 1
else
    echo -e "[${GREEN}OK${NO_COLOR}]"

    echo ""
    echo -e "section_start:`date +%s`:migrate_application_logs_section\r\e[0KLogs from migration application"
    kubectl logs job/migrate-application --namespace=${PROJECT_NAME}
    echo -e "section_end:`date +%s`:migrate_application_logs_section\r\e[0K"
    echo ""

    echo -n "Deploy new cron container "
    runCommand "ERROR" "kustomize build --load-restrictor LoadRestrictionsNone \"${CONFIGURATION_TARGET_PATH}/kustomize/cron\" | kubectl apply -f -"
fi

echo "Deploy new Webserver and PHP-FPM container:"

# The deployments of the webserver kustomization the deployment waits for
if component_enabled "STOREFRONT"; then
    WEBSERVER_ROLLOUT_DEPLOYMENTS="deployment/webserver-php-fpm deployment/storefront"
else
    WEBSERVER_ROLLOUT_DEPLOYMENTS="deployment/webserver-php-fpm"
fi

if [ $DISPLAY_FINAL_CONFIGURATION -eq "1" ]; then
    if component_enabled "STOREFRONT"; then
        echo -n "    Show PHP-FPM container configuration with Storefront"
    else
        echo -n "    Show PHP-FPM container configuration "
    fi
    runCommand "ERROR" "kustomize build --load-restrictor LoadRestrictionsNone \"${CONFIGURATION_TARGET_PATH}/kustomize/webserver\""

    echo ""
    echo -e "section_start:`date +%s`:deploy_php_fpm_section\r\e[0K Show PHP-FPM configuration"
    echo "${LAST_COMMAND_OUTPUT}"
    echo -e "section_end:`date +%s`:deploy_php_fpm_section\r\e[0K"
    echo ""
fi

if [ ${ENABLE_AUTOSCALING} = true ]; then
    echo -n "    Delete previous Horizontal pod autoscaler for Backend "
    runCommand "SKIP" "kubectl delete hpa webserver-php-fpm --namespace=${PROJECT_NAME}"

    if component_enabled "STOREFRONT"; then
        echo -n "    Delete previous Horizontal pod autoscaler for Storefront "
        runCommand "SKIP" "kubectl delete hpa storefront --namespace=${PROJECT_NAME}"
    fi
fi

if component_enabled "STOREFRONT"; then
    echo -n "    Deploy Webserver and PHP-FPM container with Storefront"
else
    echo -n "    Deploy Webserver and PHP-FPM container "
fi
runCommand "ERROR" "kustomize build --load-restrictor LoadRestrictionsNone  \"${CONFIGURATION_TARGET_PATH}/kustomize/webserver\" | kubectl apply -f -"

# The TTFB probes (see parts/probes.sh) were applied together with the webserver. The probes created by the package that are no longer
# configured are deleted, the probes created by other means do not have its labels and are left untouched.
if [ "${TTFB_PROBES_MANAGED:-0}" = "1" ]; then
    if [ "${TTFB_PROBES_INCOMPLETE:-0}" = "1" ]; then
        # Some configured probe was skipped with a warning (see parts/probes.sh). Deleting now would remove a probe that is still wanted,
        # so nothing is deleted until the configuration is fixed.
        echo -e "    Delete TTFB probes that are no longer configured [${YELLOW}SKIP${NO_COLOR}] some TTFB probes were not generated, see the warnings above"
    else
        echo -n "    Delete TTFB probes that are no longer configured "
        runCommand "SKIP" "kubectl delete probes.monitoring.coreos.com --namespace=${PROJECT_NAME} --selector='$(ttfb_stale_probes_selector)'"
    fi
fi

if component_enabled "STOREFRONT"; then
    echo -n "    Waiting for start new PHP-FPM and Storefront container (In case of fail you need to manually check what is state of application)"
else
    echo -n "    Waiting for start new PHP-FPM container (In case of fail you need to manually check what is state of application) "
fi
runCommand "ERROR" "kubectl rollout status --namespace=${PROJECT_NAME} ${WEBSERVER_ROLLOUT_DEPLOYMENTS} --watch"

if [ ${ENABLE_AUTOSCALING} = true ]; then
    echo -n "    Deploy Horizontal pod autoscaler for Backend "

    if [ ${RUNNING_PRODUCTION} -eq "0" ]; then
        yq e -i '.spec.minReplicas = 2' "${CONFIGURATION_TARGET_PATH}/horizontalPodAutoscaler.yaml"
        yq e -i '.spec.maxReplicas = 2' "${CONFIGURATION_TARGET_PATH}/horizontalPodAutoscaler.yaml"
    fi

    runCommand "ERROR" "kubectl apply -f ${CONFIGURATION_TARGET_PATH}/horizontalPodAutoscaler.yaml"

    if component_enabled "STOREFRONT"; then
        echo -n "    Deploy Horizontal pod autoscaler for Storefront "

        if [ ${RUNNING_PRODUCTION} -eq "0" ]; then
            yq e -i '.spec.minReplicas = 2' "${CONFIGURATION_TARGET_PATH}/horizontalStorefrontAutoscaler.yaml"
            yq e -i '.spec.maxReplicas = 2' "${CONFIGURATION_TARGET_PATH}/horizontalStorefrontAutoscaler.yaml"
        fi

        runCommand "ERROR" "kubectl apply -f ${CONFIGURATION_TARGET_PATH}/horizontalStorefrontAutoscaler.yaml"
    fi
fi

# A pod of the new version, those of the previous one may still be terminating
RUNNING_WEBSERVER_PHP_FPM_POD=$(ready_pod_name "webserver-php-fpm")

echo -n "Disable maintenance page "
runCommand "ERROR" "kubectl exec ${RUNNING_WEBSERVER_PHP_FPM_POD} --namespace=${PROJECT_NAME} -- ./phing maintenance-off"

echo -n "Clean old redis keys "
runCommand "FAILED" "kubectl exec ${RUNNING_WEBSERVER_PHP_FPM_POD} --namespace=${PROJECT_NAME} -- ./phing clean-redis-old"

if component_enabled "STOREFRONT"; then
    echo -n "Clean storefront cache (queries and translations) "
    runCommand "FAILED" "kubectl exec ${RUNNING_WEBSERVER_PHP_FPM_POD} --namespace=${PROJECT_NAME} -- ./phing clean-redis-storefront"
fi

if kubectl exec ${RUNNING_WEBSERVER_PHP_FPM_POD} --namespace=${PROJECT_NAME} -- ./phing -l 2>/dev/null | grep -q "build-deploy-part-3-non-blocking"; then
    echo -n "Run non-blocking post-deploy tasks "
    runCommand "FAILED" "kubectl exec ${RUNNING_WEBSERVER_PHP_FPM_POD} --namespace=${PROJECT_NAME} -- ./phing build-deploy-part-3-non-blocking"
fi

if [ -z ${DISABLE_WEBSITE_RUNNING_CHECK} ]; then
    DISABLE_WEBSITE_RUNNING_CHECK=false
fi


function checkDomainIsRunning() {
    local domainHostname=$1
    local forcedHttpAuthDomain
    local -a forcedHttpAuthHostnames=()
    local curlHeadersFile
    local curlErrorFile
    local curlExitCode=0
    local curlResult
    local curlFinalUrl curlRedirects curlRemoteIp curlTimeFirstByte curlTimeTotal
    echo -n "Check if website is running (${domainHostname}) "

    # FORCE_HTTP_AUTH_IN_PRODUCTION lists the names of the variables of the domains (as domains.sh reads it)
    for forcedHttpAuthDomain in "${FORCE_HTTP_AUTH_IN_PRODUCTION[@]}"; do
        if [[ "${forcedHttpAuthDomain}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]]; then
            forcedHttpAuthHostnames+=("${!forcedHttpAuthDomain}")
        fi
    done

    curlHeadersFile=$(mktemp)
    curlErrorFile=$(mktemp)

    # -S and the write-out are used only for the report of a failed check
    local curlOptions=(-L -s -S -o /dev/null -D "${curlHeadersFile}" -w '%{http_code}|%{url_effective}|%{num_redirects}|%{remote_ip}|%{time_starttransfer}|%{time_total}')

    if [ ${RUNNING_PRODUCTION} -eq "1" ] && ! containsElement "${domainHostname}" "${forcedHttpAuthHostnames[@]}"; then
        curlResult=$(curl "${curlOptions[@]}" https://${domainHostname} 2> "${curlErrorFile}") || curlExitCode=$?
    else
        if [ -z "${HTTP_AUTH_CREDENTIALS}" ]; then
            HTTP_AUTH_CREDENTIALS="username:password"
        fi

        curlResult=$(curl --user "${HTTP_AUTH_CREDENTIALS}" "${curlOptions[@]}" https://${domainHostname} 2> "${curlErrorFile}") || curlExitCode=$?
    fi

    IFS='|' read -r CURL_RETURN_CODE curlFinalUrl curlRedirects curlRemoteIp curlTimeFirstByte curlTimeTotal <<< "${curlResult}"
    CURL_RETURN_CODE=${CURL_RETURN_CODE:-000}

    if [ ${CURL_RETURN_CODE} -eq "200" ]; then
        echo -e "[${GREEN}OK${NO_COLOR}]"
    else
        if [ ${CURL_RETURN_CODE} -eq "401" ]; then
            echo -e "[${YELLOW}SKIP${NO_COLOR}]"
            echo ""
            echo "URL could not be checked due to custom HTTP auth. Please check URL manually: https://${domainHostname}"
        else
            echo -e "[${RED}ERROR${NO_COLOR}]"
            echo ""
            echo "    HTTP status code: ${CURL_RETURN_CODE} (000 means that no response was received)"
            echo "    Final URL: ${curlFinalUrl} (redirects: ${curlRedirects})"
            echo "    Remote IP address: ${curlRemoteIp:-none}"
            echo "    Time to the first byte: ${curlTimeFirstByte} s, total time: ${curlTimeTotal} s"

            if [ ${curlExitCode} -ne 0 ]; then
                echo "    curl failed with exit code ${curlExitCode}: $(cat "${curlErrorFile}")"
            fi

            if [ -s "${curlHeadersFile}" ]; then
                echo "    Response headers (of every response on the way):"
                grep -vi '^set-cookie:' "${curlHeadersFile}" | tr -d '\r' | sed '/^$/d; s/^/        /'
            fi

            rm -f "${curlHeadersFile}" "${curlErrorFile}"
            slack_notification "error"
            exit 1
        fi
    fi

    rm -f "${curlHeadersFile}" "${curlErrorFile}"
}

if [ ${DISABLE_WEBSITE_RUNNING_CHECK} = false ]; then
    for domain in "${DOMAINS[@]}"; do
        domainHostname="${!domain}"
        checkDomainIsRunning "$domainHostname"
    done
fi

# Resources deployed earlier that this deployment does not deploy are reported, not deleted
LEFTOVER_CANDIDATES=()

# The resources of the switched off components
for COMPONENT in "${SWITCHABLE_COMPONENTS[@]}"; do
    if ! component_enabled "${COMPONENT}"; then
        LEFTOVER_CANDIDATES+=($(component_cluster_resources "${COMPONENT}"))
    fi
done

# An earlier deployment without deploy/parts/domain-rabbitmq-management.sh applied the RabbitMQ
# management Ingress without a hostname, kubernetes-variables.sh does not deploy it anymore
if component_enabled "RABBITMQ" && ! configuration_deploys "Ingress/rabbitmq-domain" \
    && [ "$(yq e '.spec.rules[0].host == null' "${CONFIGURATION_TARGET_PATH}/ingress/ingress-rabbitmq.yaml")" = "true" ]
then
    LEFTOVER_CANDIDATES+=("ingress.networking.k8s.io/rabbitmq-domain")
fi

report_leftover_resources "${LEFTOVER_CANDIDATES[@]}"

slack_notification "end"
