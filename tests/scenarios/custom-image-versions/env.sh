#!/bin/bash
# Scenario-specific overrides (defaults are in lib/default-env.sh)

export PROJECT_NAME="myproject-dev"
export TAG="dev-latest"
export STOREFRONT_TAG="dev-latest"
export DOMAIN_HOSTNAME_1="dev.example.com"
export DOMAIN_COUNT=1

# Images set as CI/CD variables
export RABBITMQ_VERSION="rabbitmq:4.1.4-management-alpine"
export GOTENBERG_VERSION="registry.example.com/mirror/gotenberg:8.20"
