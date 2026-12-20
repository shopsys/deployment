#!/bin/bash

# Test helper functions for deployment manifest testing

RED='\e[31m'
GREEN='\e[32m'
YELLOW='\e[33m'
BLUE='\e[34m'
NO_COLOR='\e[39m'
BOLD='\e[1m'
RESET='\e[0m'

# Counter for test results
TESTS_PASSED=0
TESTS_FAILED=0
TESTS_SKIPPED=0

# Print colored output
print_info() {
    echo -e "${BLUE}[INFO]${NO_COLOR} $1"
}

print_success() {
    echo -e "${GREEN}[PASS]${NO_COLOR} $1"
}

print_error() {
    echo -e "${RED}[FAIL]${NO_COLOR} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARN]${NO_COLOR} $1"
}

print_header() {
    echo ""
    echo -e "${BOLD}═══════════════════════════════════════════════════════════${RESET}"
    echo -e "${BOLD} $1${RESET}"
    echo -e "${BOLD}═══════════════════════════════════════════════════════════${RESET}"
}

print_scenario_header() {
    echo ""
    echo -e "${BOLD}───────────────────────────────────────────────────────────${RESET}"
    echo -e "${BOLD} Scenario: $1${RESET}"
    echo -e "${BOLD}───────────────────────────────────────────────────────────${RESET}"
}

# Compare two YAML files
# Returns 0 if identical, 1 if different
compare_yaml() {
    local expected="$1"
    local actual="$2"
    local name="$3"

    # The counters are incremented by an assignment: "((COUNTER++))" evaluates to the previous
    # value, so it fails for 0 and would stop the runner (set -e) after the first file
    if [ ! -f "$expected" ]; then
        print_warning "Expected file not found: $expected"
        TESTS_SKIPPED=$((TESTS_SKIPPED + 1))
        return 2
    fi

    if [ ! -f "$actual" ]; then
        print_error "Generated file not found: $actual"
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 1
    fi

    # Use diff to compare
    if diff -q "$expected" "$actual" > /dev/null 2>&1; then
        print_success "$name"
        TESTS_PASSED=$((TESTS_PASSED + 1))
        return 0
    else
        print_error "$name"
        TESTS_FAILED=$((TESTS_FAILED + 1))

        # Always show diff on failure
        echo ""
        diff -u "$expected" "$actual" | head -100
        echo ""
        return 1
    fi
}

# Compare directories containing YAML files
compare_directories() {
    local expected_dir="$1"
    local actual_dir="$2"
    local prefix="${3:-}"

    if [ ! -d "$expected_dir" ]; then
        print_warning "Expected directory not found: $expected_dir"
        return 2
    fi

    # Find all YAML files in expected directory
    while IFS= read -r -d '' expected_file; do
        local relative_path="${expected_file#$expected_dir/}"
        local actual_file="$actual_dir/$relative_path"
        local test_name="${prefix}${relative_path}"

        # A different file must not stop the comparison of the others, the result is counted
        compare_yaml "$expected_file" "$actual_file" "$test_name" || true
    done < <(find "$expected_dir" -type f \( -name "*.yaml" -o -name "*.yml" -o -name "*.log" \) -print0)

    # An output without an expected file would not be compared at all (e.g. an expected file that was not committed)
    local actual_file
    while IFS= read -r -d '' actual_file; do
        if [ ! -f "$expected_dir/${actual_file#$actual_dir/}" ]; then
            print_error "${prefix}${actual_file#$actual_dir/}: no expected file, run with --update to create it"
            TESTS_FAILED=$((TESTS_FAILED + 1))
        fi
    done < <(find "$actual_dir" -type f \( -name "*.yaml" -o -name "*.yml" -o -name "*.log" \) -print0)
}

# Build kustomize output for a given path the same way as deploy/parts/deploy.sh does. A failing
# build leaves the error of kustomize in the output file, so the comparison shows it.
build_kustomize() {
    local kustomize_path="$1"
    local output_file="$2"

    kustomize build --load-restrictor LoadRestrictionsNone "$kustomize_path" > "$output_file" 2>&1
}

# Invariants of the generated consumer manifests, checked independently of the expected files (see tests/README.md)
check_consumer_invariants() {
    local scenario_name="$1"
    local output_dir="$2"
    local test_tmp="$3"
    local manifest="${output_dir}/migrate-continuous-deploy.yaml"
    local prefix="${scenario_name}: invariant: "
    local failed=0

    # a configuration that cannot be built is compared as the error of the build (a scenario testing it)
    if [ ! -f "$manifest" ] || ! grep -q '^kind: ' "$manifest"; then
        return 0
    fi

    local consumers hpas hpa_targets name
    consumers=$(yq e -N 'select(.kind == "Deployment" and (.metadata.name | test("^consumer-"))) | .metadata.name' "$manifest")
    hpas=$(yq e -N 'select(.kind == "HorizontalPodAutoscaler" and .metadata.labels["consumer-autoscaling"] == "true") | .metadata.name' "$manifest")
    # an autoscaler is bound to its deployment by scaleTargetRef, not by its name (a project template may name the autoscalers differently)
    hpa_targets=$(yq e -N 'select(.kind == "HorizontalPodAutoscaler" and .metadata.labels["consumer-autoscaling"] == "true") | .spec.scaleTargetRef.name' "$manifest")

    # A project that did not source consumers.sh has no consumer of consumers.yaml generated (those of DEFAULT_CONSUMERS may be),
    # every simulated deployment has to refuse it before it touches the cluster
    if [ -f "${test_tmp}/deploy/consumers.yaml" ] && grep -q "deploy/parts/consumers.sh was not sourced" "${test_tmp}/output.raw"; then
        local deploy_log not_refused=""
        for deploy_log in "${output_dir}"/deploy-*.log; do
            # the Slack notification of the stop (python stand-in, see lib/deploy-simulation/bin/python) does not touch the cluster
            if [ ! -f "$deploy_log" ] || [ "$(grep -v '^python slack-notification.py configuration-error ' "$deploy_log")" != "exit status: 1" ]; then
                not_refused+=" $(basename "$deploy_log")"
            fi
        done
        if [ -z "$not_refused" ]; then
            print_success "${prefix}consumers.sh is not sourced and every deployment is refused before it touches the cluster"
            TESTS_PASSED=$((TESTS_PASSED + 1))
        else
            print_error "${prefix}consumers.sh is not sourced, but the deployment is not refused:${not_refused}"
            TESTS_FAILED=$((TESTS_FAILED + 1))
            failed=1
        fi
    elif [ -f "${test_tmp}/deploy/consumers.yaml" ]; then
        # consumers of DEFAULT_CONSUMERS with other names may be deployed alongside, so only the declared ones are looked up
        local declared missing
        declared=$(yq e '.consumers[].name | "consumer-" + .' "${test_tmp}/deploy/consumers.yaml")
        missing=$(comm -23 <(echo "$declared" | sort) <(echo "$consumers" | sort))
        if [ -z "$missing" ]; then
            print_success "${prefix}all $(echo "$declared" | grep -c .) consumers from consumers.yaml have a deployment"
            TESTS_PASSED=$((TESTS_PASSED + 1))
        else
            print_error "${prefix}consumers from consumers.yaml without a deployment: $(echo $missing)"
            TESTS_FAILED=$((TESTS_FAILED + 1)); failed=1
        fi
    fi

    for name in $consumers; do
        local env_count replicas has_hpa
        env_count=$(yq e "select(.kind == \"Deployment\" and .metadata.name == \"${name}\") | .spec.template.spec.containers[0].env | length" "$manifest")
        replicas=$(yq e "select(.kind == \"Deployment\" and .metadata.name == \"${name}\") | .spec.replicas" "$manifest")
        has_hpa=$(echo "$hpa_targets" | grep -cx "$name" || true)

        # environment-variables.sh injects ENVIRONMENT_VARIABLES only into consumer deployments that already exist when it runs
        if [ "$env_count" -gt 0 ]; then
            print_success "${prefix}${name} has ${env_count} environment variables"
            TESTS_PASSED=$((TESTS_PASSED + 1))
        else
            print_error "${prefix}${name} has no environment variables (parts sourced in wrong order?)"
            TESTS_FAILED=$((TESTS_FAILED + 1)); failed=1
        fi

        if [ "$has_hpa" -gt 0 ] && [ "$replicas" != "null" ]; then
            print_error "${prefix}${name} has an autoscaler but also static replicas ${replicas}"
            TESTS_FAILED=$((TESTS_FAILED + 1)); failed=1
        elif [ "$has_hpa" -eq 0 ] && ! [[ "$replicas" =~ ^[0-9]+$ ]]; then
            print_error "${prefix}${name} has no autoscaler and no static replicas"
            TESTS_FAILED=$((TESTS_FAILED + 1)); failed=1
        else
            print_success "${prefix}${name} replicas ownership is consistent (hpa=${has_hpa}, replicas=${replicas})"
            TESTS_PASSED=$((TESTS_PASSED + 1))
        fi
    done

    for name in $hpas; do
        local target queues min max
        target=$(yq e "select(.kind == \"HorizontalPodAutoscaler\" and .metadata.name == \"${name}\") | .spec.scaleTargetRef.name" "$manifest")
        queues=$(yq e "select(.kind == \"HorizontalPodAutoscaler\" and .metadata.name == \"${name}\") | .spec.metrics[0].external.metric.selector.matchExpressions[0].values | length" "$manifest")
        min=$(yq e "select(.kind == \"HorizontalPodAutoscaler\" and .metadata.name == \"${name}\") | .spec.minReplicas" "$manifest")
        max=$(yq e "select(.kind == \"HorizontalPodAutoscaler\" and .metadata.name == \"${name}\") | .spec.maxReplicas" "$manifest")

        if echo "$consumers" | grep -qx "$target" && [ "$queues" -gt 0 ] && [ "$min" -ge 0 ] && [ "$max" -gt "$min" ]; then
            print_success "${prefix}${name} autoscaler targets ${target}, ${queues} queue(s), ${min}-${max} replicas"
            TESTS_PASSED=$((TESTS_PASSED + 1))
        else
            print_error "${prefix}${name} autoscaler is broken (target=${target}, queues=${queues}, min=${min}, max=${max})"
            TESTS_FAILED=$((TESTS_FAILED + 1)); failed=1
        fi
    done

    return $failed
}

# Reset test counters
reset_counters() {
    TESTS_PASSED=0
    TESTS_FAILED=0
    TESTS_SKIPPED=0
}

# Print test summary
print_summary() {
    local total=$((TESTS_PASSED + TESTS_FAILED + TESTS_SKIPPED))

    echo ""
    echo -e "${BOLD}═══════════════════════════════════════════════════════════${RESET}"
    echo -e "${BOLD} Test Summary${RESET}"
    echo -e "${BOLD}═══════════════════════════════════════════════════════════${RESET}"
    echo -e "  ${GREEN}Passed:${NO_COLOR}  $TESTS_PASSED"
    echo -e "  ${RED}Failed:${NO_COLOR}  $TESTS_FAILED"
    echo -e "  ${YELLOW}Skipped:${NO_COLOR} $TESTS_SKIPPED"
    echo -e "  Total:   $total"
    echo ""

    if [ $TESTS_FAILED -eq 0 ]; then
        echo -e "${GREEN}${BOLD}All tests passed!${RESET}"
        return 0
    else
        echo -e "${RED}${BOLD}Some tests failed!${RESET}"
        return 1
    fi
}

# Cleanup function
cleanup_test_env() {
    local test_tmp_dir="$1"
    if [ -d "$test_tmp_dir" ] && [ "$KEEP_TMP" != "1" ]; then
        rm -rf "$test_tmp_dir"
    fi
}