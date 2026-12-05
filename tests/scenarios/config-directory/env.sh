#!/bin/bash
# Scenario-specific overrides (defaults are in lib/default-env.sh)

export PROJECT_NAME="oldapp-production"
export DOMAIN_HOSTNAME_1="www.oldapp.example"
export DOMAIN_COUNT=1

# The configuration of the application is in app/config, its domains in domains_urls.yml
export CONFIG_DIRECTORY="app/config"
export TEST_DOMAINS_URLS_DIST="app/config/domains_urls.yml.dist"

unset STOREFRONT_TAG RABBITMQ_DEFAULT_USER RABBITMQ_DEFAULT_PASS RABBITMQ_IP_WHITELIST
