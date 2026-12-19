#!/bin/bash -e

# Generates consumer deployments and their Horizontal pod autoscalers from ${BASE_PATH}/deploy/consumers.yaml, see docs/guides/consumers.md.
# Must be sourced before environment-variables.sh and kubernetes-variables.sh, which fill in the generated deployments

echo -n "Prepare Consumers "

assertVariable "BASE_PATH"
assertVariable "CONFIGURATION_TARGET_PATH"

ENABLE_CONSUMER_AUTOSCALING="${ENABLE_CONSUMER_AUTOSCALING:-false}"

CONSUMERS_YAML_PATH="${BASE_PATH}/deploy/consumers.yaml"

if [ ! -f "${CONSUMERS_YAML_PATH}" ]; then
    echo -e "[${YELLOW}SKIP${NO_COLOR}]"
    return
fi

# Any other value (1, True, ...) would silently disable the autoscaling and delete the deployed autoscalers
if [ "${ENABLE_CONSUMER_AUTOSCALING}" != true ] && [ "${ENABLE_CONSUMER_AUTOSCALING}" != false ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] ENABLE_CONSUMER_AUTOSCALING must be true or false, got '${ENABLE_CONSUMER_AUTOSCALING}'"
fi

# environment-variables.sh unsets the array after injecting it
if ! declare -p ENVIRONMENT_VARIABLES > /dev/null 2>&1; then
    configuration_error "[${RED}ERROR${NO_COLOR}] consumers.sh must be sourced before environment-variables.sh in deploy-project.sh"
fi

# Anchors, aliases and merge keys (<<) are resolved first, the rules below would not see through them.
# By the YAML specification the keys written next to a merge key win over the merged ones. yq lets the merged ones win when the merge key
# is written after them, unless it is told to follow the specification (the flag is not known to the older versions of yq).
CONSUMERS_YQ_FLAGS=()
if yq --help 2>&1 | grep -q -- '--yaml-fix-merge-anchor-to-spec'; then
    CONSUMERS_YQ_FLAGS=(--yaml-fix-merge-anchor-to-spec=true)
fi

# The assignment of a failing command would stop the deployment without a message (errexit)
if ! CONSUMERS_YAML=$(yq "${CONSUMERS_YQ_FLAGS[@]}" e 'explode(.)' "${CONSUMERS_YAML_PATH}" 2> /dev/null); then
    CONSUMERS_YAML_ERROR=$(yq "${CONSUMERS_YQ_FLAGS[@]}" e 'explode(.)' "${CONSUMERS_YAML_PATH}" 2>&1 > /dev/null) || true
    configuration_error "[${RED}ERROR${NO_COLOR}] deploy/consumers.yaml cannot be read:" ${CONSUMERS_YAML_ERROR:+"${CONSUMERS_YAML_ERROR}"}
fi

if [ "$(yq e '(.consumers | tag) == "!!seq" and (.consumers | length) > 0 and ([.consumers[] | tag == "!!map"] | all)' - <<< "${CONSUMERS_YAML}")" != true ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] deploy/consumers.yaml must declare a non-empty list of consumers (each with name, transports, replicas) under the consumers key"
fi

# The deployment consumer-<name> labels its pods app=consumer-<name>, a label value of at most 63 characters.
# The regexes of the names also keep the field separators of the lines read by the loop below (semicolon and space) out of the values
INVALID_CONSUMER_NAMES=$(yq e '.consumers[] | (.name // "") | select(tostring | test("^[a-z0-9]([a-z0-9-]{0,52}[a-z0-9])?$") | not) | "Consumer name must match ^[a-z0-9]([a-z0-9-]{0,52}[a-z0-9])?$ (lowercase, starting and ending with a letter or digit, at most 54 characters), got '"'"'" + tostring + "'"'"'"' - <<< "${CONSUMERS_YAML}")

if [ -n "${INVALID_CONSUMER_NAMES}" ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}]" "${INVALID_CONSUMER_NAMES}"
fi

# Consumers of DEFAULT_CONSUMERS (the merge phase, another process) and of orchestration/kubernetes/deployments are known only
# from the manifests consumer-<name>.yaml already present, a name declared there too would be overwritten by the generated one
EXISTING_CONSUMER_NAMES=$(compgen -G "${CONFIGURATION_TARGET_PATH}/deployments/consumer-*.yaml" | sed 's|^.*/consumer-\(.*\)\.yaml$|\1|' || true)
DUPLICATE_CONSUMER_NAMES=$( (yq e '.consumers[].name' - <<< "${CONSUMERS_YAML}"; echo "${EXISTING_CONSUMER_NAMES}") | sed '/^$/d' | sort | uniq -d)

if [ -n "${DUPLICATE_CONSUMER_NAMES}" ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}] Consumer names must be unique across deploy/consumers.yaml, DEFAULT_CONSUMERS and orchestration/kubernetes/deployments, declared more than once:" "${DUPLICATE_CONSUMER_NAMES}"
fi

# Queue names become label selector values of the HPA metric, hence the Kubernetes label value rules
INVALID_NAMES=$(yq e '.consumers[] | (.name // "") as $consumer | ((.transports // []), (select((.autoscaling | tag) == "!!map") | .autoscaling.queues // [])) | select(tag == "!!seq") | .[] | select(tag != "!!str" or (test("^[A-Za-z0-9]([A-Za-z0-9_.-]{0,61}[A-Za-z0-9])?$") | not)) | "Consumer '"'"'" + $consumer + "'"'"': transport or queue name must be a string (quote a number or a boolean) matching ^[A-Za-z0-9]([A-Za-z0-9_.-]{0,61}[A-Za-z0-9])?$, got '"'"'" + tostring + "'"'"'"' - <<< "${CONSUMERS_YAML}")

if [ -n "${INVALID_NAMES}" ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}]" "${INVALID_NAMES}"
fi

# Every consumer is validated regardless of ENABLE_CONSUMER_AUTOSCALING, so that a broken declaration fails on every environment.
# yq quirks the rules rely on: the comma binds looser than the pipe (hence the parentheses around each group), a message not referring
# to the current node is emitted even when select() matched nothing, and traversing .autoscaling.* creates the missing key,
# so has("autoscaling") is evaluated first. The numbers must be written in decimal and fit a 32-bit integer of the API:
# yq tags 0x10 or 1_000 as integers too, but the threshold is copied to the autoscaler as written (a quantity, not an integer).
CONSUMER_RULES=$(cat <<'YQ'
.consumers[] | (
    (select(((.transports | tag) != "!!seq") or ((.transports | length) == 0)) | "Consumer '" + ((.name // "") | tostring) + "': transports must be a non-empty list"),
    (select(((.replicas | tag) != "!!int") or ((.replicas | tostring | test("^(0|[1-9][0-9]{0,8})$")) | not)) | "Consumer '" + ((.name // "") | tostring) + "': replicas must be a non-negative integer, got '" + (.replicas | tostring) + "'"),
    (select(has("autoscaling") and ((.autoscaling | tag) != "!!map")) | "Consumer '" + ((.name // "") | tostring) + "': autoscaling must be a map with minReplicas, maxReplicas, threshold and optional queues, got '" + (.autoscaling | tostring) + "'"),
    (select(has("autoscaling") and ((.autoscaling | tag) == "!!map")) | (
        (select(((.autoscaling.minReplicas | tag) != "!!int") or ((.autoscaling.minReplicas | tostring | test("^(0|[1-9][0-9]{0,8})$")) | not)) | "Consumer '" + ((.name // "") | tostring) + "': autoscaling.minReplicas must be a non-negative integer (0 needs the HPAScaleToZero feature gate on the cluster), got '" + (.autoscaling.minReplicas | tostring) + "'"),
        (select(((.autoscaling.maxReplicas | tag) != "!!int") or ((.autoscaling.maxReplicas | tostring | test("^(0|[1-9][0-9]{0,8})$")) | not)) | "Consumer '" + ((.name // "") | tostring) + "': autoscaling.maxReplicas must be an integer greater than autoscaling.minReplicas, got '" + (.autoscaling.maxReplicas | tostring) + "'"),
        (select(((.autoscaling.minReplicas | tag) == "!!int") and ((.autoscaling.maxReplicas | tag) == "!!int") and ((.autoscaling.minReplicas | tostring | test("^(0|[1-9][0-9]{0,8})$"))) and ((.autoscaling.maxReplicas | tostring | test("^(0|[1-9][0-9]{0,8})$"))) and (.autoscaling.maxReplicas <= .autoscaling.minReplicas)) | "Consumer '" + ((.name // "") | tostring) + "': autoscaling.maxReplicas (" + (.autoscaling.maxReplicas | tostring) + ") must be greater than autoscaling.minReplicas (" + (.autoscaling.minReplicas | tostring) + ")"),
        (select(((.autoscaling.threshold | tag) != "!!int") or ((.autoscaling.threshold | tostring | test("^[1-9][0-9]{0,8}$")) | not)) | "Consumer '" + ((.name // "") | tostring) + "': autoscaling.threshold must be a positive integer of ready messages per pod, got '" + (.autoscaling.threshold | tostring) + "'"),
        (select((.autoscaling | has("queues")) and (((.autoscaling.queues | tag) != "!!seq") or ((.autoscaling.queues | length) == 0))) | "Consumer '" + ((.name // "") | tostring) + "': autoscaling.queues must be a non-empty list (or omitted to use transports)")
    ))
)
YQ
)
# A misspelled key (queue, autoscalling) would be silently ignored: the consumer would not be autoscaled, or would watch other queues
CONSUMER_KEYS_RULES=$(cat <<'YQ'
.consumers[] | ((.name // "") | tostring) as $consumer | (
    (keys | .[] | select(. != "name" and . != "transports" and . != "replicas" and . != "autoscaling") | "Consumer '" + $consumer + "': unknown key '" + tostring + "', allowed are name, transports, replicas and autoscaling"),
    (select(has("autoscaling")) | .autoscaling | select(tag == "!!map") | keys | .[] | select(. != "minReplicas" and . != "maxReplicas" and . != "threshold" and . != "queues") | "Consumer '" + $consumer + "': unknown key 'autoscaling." + tostring + "', allowed are minReplicas, maxReplicas, threshold and queues")
)
YQ
)
if ! INVALID_FIELDS=$(yq e "${CONSUMER_KEYS_RULES}" - <<< "${CONSUMERS_YAML}" && yq e "${CONSUMER_RULES}" - <<< "${CONSUMERS_YAML}"); then
    configuration_error "[${RED}ERROR${NO_COLOR}] deploy/consumers.yaml cannot be validated"
fi

if [ -n "${INVALID_FIELDS}" ]; then
    configuration_error "[${RED}ERROR${NO_COLOR}]" "${INVALID_FIELDS}"
fi

CONSUMERS_LINES=$(yq e '.consumers[] | [(has("autoscaling") | tostring), .name, (.transports | join(" ")), .replicas, (.autoscaling.minReplicas // ""), (.autoscaling.maxReplicas // ""), (.autoscaling.threshold // ""), ((.autoscaling.queues // .transports) | join(" "))] | join(";")' - <<< "${CONSUMERS_YAML}")

while IFS=";" read -r HAS_AUTOSCALING NAME TRANSPORT_NAMES REPLICAS_COUNT MIN_REPLICAS MAX_REPLICAS SCALE_THRESHOLD QUEUE_NAMES; do
    create_consumer_deployment_manifest "${NAME}" "${TRANSPORT_NAMES}" "${REPLICAS_COUNT}"

    if [ "${HAS_AUTOSCALING}" = true ] && [ "${ENABLE_CONSUMER_AUTOSCALING}" = true ]; then
        # The autoscaler owns the replicas count, a static count in the deployment would reset it on every deploy
        yq e -i 'del(.spec.replicas)' "${CONFIGURATION_TARGET_PATH}/deployments/consumer-${NAME}.yaml"

        create_consumer_hpa_manifest "${NAME}" "${MIN_REPLICAS}" "${MAX_REPLICAS}" "${SCALE_THRESHOLD}" "${QUEUE_NAMES}"
    fi
done <<< "${CONSUMERS_LINES}"

unset CONSUMERS_YAML_PATH CONSUMERS_YAML CONSUMERS_YQ_FLAGS INVALID_CONSUMER_NAMES EXISTING_CONSUMER_NAMES DUPLICATE_CONSUMER_NAMES INVALID_NAMES CONSUMER_RULES CONSUMER_KEYS_RULES INVALID_FIELDS CONSUMERS_LINES HAS_AUTOSCALING NAME TRANSPORT_NAMES REPLICAS_COUNT MIN_REPLICAS MAX_REPLICAS SCALE_THRESHOLD QUEUE_NAMES

# validate_configuration stops the deployment of a project with consumers.yaml that did not source this part
CONSUMERS_YAML_PROCESSED=1

echo -e "[${GREEN}OK${NO_COLOR}]"
