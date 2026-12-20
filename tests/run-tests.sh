#!/bin/bash
set -e

# Deployment Manifest Test Runner
# ================================
# This script runs test scenarios to verify Kubernetes manifest generation.
#
# Usage:
#   ./run-tests.sh                    # Run all scenarios
#   ./run-tests.sh scenario-name      # Run specific scenario
#   ./run-tests.sh --list             # List available scenarios
#   ./run-tests.sh --update           # Update expected files

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# Source helper functions
source "${SCRIPT_DIR}/lib/test-helpers.sh"

# Configuration
SCENARIOS_DIR="${SCRIPT_DIR}/scenarios"
# Tests of a script of the package that is not a deployment, scripts/<name>/test.sh (see README.md)
SCRIPTS_DIR="${SCRIPT_DIR}/scripts"
TMP_DIR="${SCRIPT_DIR}/tmp"

# Options (can also be set via environment variables for backwards compatibility)
UPDATE_MODE="${UPDATE:-0}"
KEEP_TMP="${KEEP_TMP:-0}"
LIST_ONLY=0
SPECIFIC_SCENARIO=""

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --list|-l)
            LIST_ONLY=1
            shift
            ;;
        --update|-u)
            UPDATE_MODE=1
            shift
            ;;
        --keep-tmp|-k)
            KEEP_TMP=1
            shift
            ;;
        --help|-h)
            echo "Usage: $0 [OPTIONS] [scenario-name]"
            echo ""
            echo "Options:"
            echo "  --list, -l      List available scenarios"
            echo "  --update, -u    Update expected files with generated output"
            echo "  --keep-tmp, -k  Keep temporary files after tests"
            echo "  --help, -h      Show this help message"
            echo ""
            echo "Examples:"
            echo "  $0                          # Run all tests"
            echo "  $0 basic-production         # Run specific scenario"
            echo "  $0 --update                 # Update all expected files"
            echo "  $0 --update basic-production  # Update specific scenario"
            exit 0
            ;;
        -*)
            echo "Unknown option: $1"
            echo "Use --help for usage information"
            exit 1
            ;;
        *)
            SPECIFIC_SCENARIO="$1"
            shift
            ;;
    esac
done

# Export for helper functions
export KEEP_TMP

# List scenarios if requested
if [ $LIST_ONLY -eq 1 ]; then
    echo "Available test scenarios:"
    echo ""
    for scenario_dir in "${SCENARIOS_DIR}"/*/; do
        if [ -d "$scenario_dir" ]; then
            scenario_name=$(basename "$scenario_dir")
            description=""
            if [ -f "${scenario_dir}/description.txt" ]; then
                description=" - $(cat "${scenario_dir}/description.txt")"
            fi
            echo "  ${scenario_name}${description}"
        fi
    done
    echo ""
    echo "Available script tests:"
    echo ""
    for script_test in "${SCRIPTS_DIR}"/*/test.sh; do
        if [ -f "$script_test" ]; then
            echo "  $(basename "$(dirname "$script_test")")"
        fi
    done
    exit 0
fi

# Check for required tools
check_requirements() {
    local missing=0

    if ! command -v yq &> /dev/null; then
        print_error "yq is required but not installed"
        missing=1
    fi

    if ! command -v kustomize &> /dev/null; then
        print_error "kustomize is required but not installed"
        missing=1
    fi

    if [ $missing -eq 1 ]; then
        exit 1
    fi
}

# Set up a test environment for a scenario
setup_test_environment() {
    local scenario_name="$1"
    local domain_count="$2"
    # The configuration directory of the application and the file of its domains
    local domains_urls_dist="${3:-config/domains_urls.yaml.dist}"
    local test_tmp="${TMP_DIR}/${scenario_name}"

    # Clean up previous run
    rm -rf "$test_tmp"
    mkdir -p "$test_tmp"

    # Create project structure that mimics a real project
    mkdir -p "${test_tmp}/vendor/shopsys/deployment"
    mkdir -p "${test_tmp}/orchestration"
    mkdir -p "$(dirname "${test_tmp}/${domains_urls_dist}")"
    mkdir -p "${test_tmp}/var/deployment"
    mkdir -p "${test_tmp}/deploy"

    # Link the actual kubernetes manifests and deploy scripts
    ln -s "${PROJECT_ROOT}/kubernetes" "${test_tmp}/vendor/shopsys/deployment/kubernetes"
    ln -s "${PROJECT_ROOT}/deploy" "${test_tmp}/vendor/shopsys/deployment/deploy"

    # Provide required project-level overrides that are no longer shipped by deployment package.
    local fixtures_orchestration_path="${PROJECT_ROOT}/tests/fixtures/orchestration"
    if [ -d "${fixtures_orchestration_path}" ]; then
        cp -R "${fixtures_orchestration_path}/." "${test_tmp}/orchestration/"
    fi

    # Scenario-specific project overrides
    if [ -d "${SCENARIOS_DIR}/${scenario_name}/orchestration" ]; then
        cp -R "${SCENARIOS_DIR}/${scenario_name}/orchestration/." "${test_tmp}/orchestration/"
    fi

    # Create domains_urls.yaml.dist dynamically based on domain count
    echo "domains_urls:" > "${test_tmp}/${domains_urls_dist}"
    for i in $(seq 1 ${domain_count}); do
        echo "    -   id: ${i}" >> "${test_tmp}/${domains_urls_dist}"
        echo "        url: ~" >> "${test_tmp}/${domains_urls_dist}"
    done

    # Create basicHttpAuth file (required by deploy.sh)
    mkdir -p "${test_tmp}/deploy"
    echo "testuser:\$apr1\$test\$hashedpassword" > "${test_tmp}/deploy/basicHttpAuth"

    # Provide project-level consumer declaration (read by deploy/parts/consumers.sh) when the scenario ships one
    if [ -f "${SCENARIOS_DIR}/${scenario_name}/consumers.yaml" ]; then
        cp "${SCENARIOS_DIR}/${scenario_name}/consumers.yaml" "${test_tmp}/deploy/consumers.yaml"
    fi

    echo "$test_tmp"
}

# Build kustomize outputs
build_outputs() {
    local test_tmp="$1"
    local output_dir="${test_tmp}/output"

    mkdir -p "$output_dir"

    local config_path="${test_tmp}/var/deployment/kubernetes"

    # Build webserver kustomize output
    if [ -d "${config_path}/kustomize/webserver" ]; then
        build_kustomize "${config_path}/kustomize/webserver" "${output_dir}/webserver.yaml" || true
    fi

    # Build migrate-application outputs for each type
    for deploy_type in continuous-deploy first-deploy first-deploy-with-demo-data; do
        if [ -d "${config_path}/kustomize/migrate-application/${deploy_type}" ]; then
            build_kustomize "${config_path}/kustomize/migrate-application/${deploy_type}" \
                "${output_dir}/migrate-${deploy_type}.yaml" || true
        fi
    done

    # Build cron kustomize output
    if [ -d "${config_path}/kustomize/cron" ]; then
        build_kustomize "${config_path}/kustomize/cron" "${output_dir}/cron.yaml" || true
    fi

    # The error of a failing build contains the path of the test project
    local built_file
    for built_file in "${output_dir}"/*.yaml; do
        if grep -qF "${test_tmp}" "${built_file}"; then
            replace_test_path "${test_tmp}" < "${built_file}" > "${built_file}.sanitized"
            mv "${built_file}.sanitized" "${built_file}"
        fi
    done

    # Copy individual files that aren't built by kustomize
    cp "${config_path}/horizontalPodAutoscaler.yaml" "${output_dir}/" 2>/dev/null || true
    cp "${config_path}/horizontalStorefrontAutoscaler.yaml" "${output_dir}/" 2>/dev/null || true
    cp "${config_path}/namespace.yaml" "${output_dir}/" 2>/dev/null || true

    # Commands recorded by the deploy simulation (see lib/deploy-simulation/simulate-deploy.sh)
    local simulation_dir
    for simulation_dir in "${test_tmp}"/var/deploy-simulation-*/; do
        if [ -f "${simulation_dir}/deploy.log" ]; then
            local simulation_name
            simulation_name=$(basename "${simulation_dir}")
            cp "${simulation_dir}/deploy.log" "${output_dir}/deploy-${simulation_name#deploy-simulation-}.log"
        fi
    done

    # What the scenario printed: the generation and the simulated deployments
    sanitize_output "${test_tmp}/output.raw" "${test_tmp}" > "${output_dir}/output.log"

    echo "$output_dir"
}

# Removes the colors and the carriage returns from the output and replaces the path of the
# test project, so the output does not depend on the test run
sanitize_output() {
    local output_file="$1"
    local test_tmp="$2"
    local escape
    escape=$(printf '\033')

    sed -e "s/${escape}\[[0-9;]*[A-Za-z]//g" -e "s/$(printf '\r')//g" "$output_file" | replace_test_path "$test_tmp"
}

# Replaces the path of the test project by <BASE_PATH> in the standard input
replace_test_path() {
    awk -v path="$1" '{ while ((i = index($0, path)) > 0) { $0 = substr($0, 1, i - 1) "<BASE_PATH>" substr($0, i + length(path)) } print }'
}

# Run a single test scenario
run_scenario() {
    local scenario_name="$1"
    local scenario_dir="${SCENARIOS_DIR}/${scenario_name}"

    print_scenario_header "$scenario_name"

    # Validate scenario exists
    if [ ! -d "$scenario_dir" ]; then
        print_error "Scenario not found: $scenario_name"
        return 1
    fi

    if [ ! -f "${scenario_dir}/deploy-project.sh" ]; then
        print_error "Missing deploy-project.sh in scenario: $scenario_name"
        return 1
    fi

    # Get domain count and the file of the domains of the application (TEST_DOMAINS_URLS_DIST) from env.sh
    local domain_count=1
    local domains_urls_dist="config/domains_urls.yaml.dist"
    if [ -f "${scenario_dir}/env.sh" ]; then
        domain_count=$(source "${scenario_dir}/env.sh" && echo "${DOMAIN_COUNT:-1}")
        domains_urls_dist=$(source "${scenario_dir}/env.sh" && echo "${TEST_DOMAINS_URLS_DIST:-config/domains_urls.yaml.dist}")
    fi

    # Set up test environment
    print_info "Setting up test environment..."
    local test_tmp
    test_tmp=$(setup_test_environment "$scenario_name" "$domain_count" "$domains_urls_dist")

    # Generate manifests using scenario's deploy-project.sh, which simulates the deployment at the end
    print_info "Generating manifests and simulating the deployment using deploy-project.sh..."

    # Export environment variables and run deploy-project.sh, its output is compared as output.log
    local generate_status=0
    (
        # Source default environment variables
        source "${SCRIPT_DIR}/lib/default-env.sh"

        # Source scenario-specific overrides if exists
        if [ -f "${scenario_dir}/env.sh" ]; then
            source "${scenario_dir}/env.sh"
        fi

        # Export BASE_PATH for deploy-project.sh
        export BASE_PATH="${test_tmp}"
        export CONFIGURATION_TARGET_PATH="${BASE_PATH}/var/deployment/kubernetes"
        export DEPLOY_TARGET_PATH="${BASE_PATH}/var/deployment/deploy"
        export BASIC_AUTH_PATH="${BASE_PATH}/deploy/basicHttpAuth"

        # Freeze timestamp for deterministic test output
        export FREEZE_TIMESTAMP="1234567890"

        # Change to BASE_PATH - required for relative paths in kubernetes-variables.sh
        cd "${BASE_PATH}"

        # One process per phase as in a real project, where "merge" runs in the image build and the
        # generation in the CI job, so nothing defined by the merge phase (e.g. DEFAULT_CONSUMERS)
        # leaks into the generation. A failed merge phase fails the scenario, the generation is skipped.
        # bash -e: the -e of the shebang is ignored by "bash script"
        bash -e "${scenario_dir}/deploy-project.sh" merge \
            && bash -e "${scenario_dir}/deploy-project.sh" generate
    ) > "${test_tmp}/output.raw" 2>&1 || generate_status=$?

    echo "exit status of deploy-project.sh: ${generate_status}" >> "${test_tmp}/output.raw"

    # Build kustomize outputs, a failed generation has only its output (the manifests are not complete)
    local output_dir="${test_tmp}/output"
    if [ "${generate_status}" -eq 0 ]; then
        print_info "Building kustomize outputs..."
        output_dir=$(build_outputs "$test_tmp")
    else
        print_info "The generation failed, only its output is compared"
        mkdir -p "$output_dir"
        sanitize_output "${test_tmp}/output.raw" "${test_tmp}" > "${output_dir}/output.log"
    fi

    # A scenario generating its manifests by a function of its own has to call simulate_deploy as well
    if [ "${generate_status}" -eq 0 ] && ! compgen -G "${output_dir}/deploy-*.log" > /dev/null; then
        print_error "${scenario_name}: the deployment was not simulated, call simulate_deploy at the end of the generation (see lib/scenario-base.sh)"
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 1
    fi

    # Invariants independent of the expected files, so that a wrong output cannot be recorded as expected by --update
    if [ "${generate_status}" -eq 0 ]; then
        print_info "Checking manifest invariants..."
        if ! check_consumer_invariants "$scenario_name" "$output_dir" "$test_tmp"; then
            print_error "Manifest invariants violated for scenario: $scenario_name (expected files not updated)"
            cleanup_test_env "$test_tmp"
            return 1
        fi
    fi

    # Update mode: copy generated to expected
    if [ "${UPDATE_MODE}" = "1" ]; then
        print_info "Updating expected files..."
        rm -rf "${scenario_dir}/expected"
        mkdir -p "${scenario_dir}/expected"
        cp -R "${output_dir}/." "${scenario_dir}/expected/"

        # A kustomization that cannot be built is recorded as its error, which is what some scenarios test
        local failed_builds
        failed_builds=$(grep -l '^Error: ' "${scenario_dir}/expected/"*.yaml 2> /dev/null | xargs -r -n 1 basename | tr '\n' ' ')
        if [ -n "$failed_builds" ]; then
            print_warning "${scenario_name}: recorded a failed kustomize build as expected in ${failed_builds}- make sure the scenario tests it"
        fi
        print_success "Expected files updated for scenario: $scenario_name"
        return 0
    fi

    # Compare outputs
    print_info "Comparing outputs..."
    local expected_dir="${scenario_dir}/expected"

    # A scenario without expected files tests nothing, so it fails (e.g. the expected files were not committed)
    if [ ! -d "$expected_dir" ]; then
        print_error "${scenario_name}: no expected directory found, run with --update to create it"
        TESTS_FAILED=$((TESTS_FAILED + 1))
        return 2
    fi

    compare_directories "$expected_dir" "$output_dir" "${scenario_name}: "

    # Cleanup
    cleanup_test_env "$test_tmp"
}

# Run the test of a script (scripts/<name>/test.sh), it passes with the exit status 0. It has no expected files, so
# --update only runs it.
run_script_test() {
    local name="$1"
    local output
    local status=0

    print_scenario_header "Script: $name"

    output=$("${SCRIPTS_DIR}/${name}/test.sh" 2>&1) || status=$?
    printf '%s\n' "$output" | sed 's/^/    /'

    if [ "$status" -eq 0 ]; then
        print_success "${name}: test.sh"
        TESTS_PASSED=$((TESTS_PASSED + 1))
    else
        print_error "${name}: test.sh (exit status ${status})"
        TESTS_FAILED=$((TESTS_FAILED + 1))
    fi
}

# Main execution
main() {
    print_header "Deployment Manifest Tests"

    check_requirements

    # Clean tmp directory, unless the files of the previous runs are kept (every scenario
    # recreates its own directory anyway)
    [ "$KEEP_TMP" = "1" ] || rm -rf "$TMP_DIR"
    mkdir -p "$TMP_DIR"

    reset_counters

    if [ -n "$SPECIFIC_SCENARIO" ] && [ ! -d "${SCENARIOS_DIR}/${SPECIFIC_SCENARIO}" ] && [ -f "${SCRIPTS_DIR}/${SPECIFIC_SCENARIO}/test.sh" ]; then
        # Run specific script test
        run_script_test "$SPECIFIC_SCENARIO"
    elif [ -n "$SPECIFIC_SCENARIO" ]; then
        # Run specific scenario
        run_scenario "$SPECIFIC_SCENARIO" || true
    else
        # Run all scenarios
        for scenario_dir in "${SCENARIOS_DIR}"/*/; do
            if [ -d "$scenario_dir" ] && [ -f "${scenario_dir}/deploy-project.sh" ]; then
                scenario_name=$(basename "$scenario_dir")
                run_scenario "$scenario_name" || true
            fi
        done

        for script_test in "${SCRIPTS_DIR}"/*/test.sh; do
            if [ -f "$script_test" ]; then
                run_script_test "$(basename "$(dirname "$script_test")")"
            fi
        done
    fi

    print_summary
    exit $?
}

main "$@"
