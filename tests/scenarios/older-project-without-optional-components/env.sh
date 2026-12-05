#!/bin/bash
# Scenario-specific overrides (defaults are in lib/default-env.sh)

export PROJECT_NAME="oldshop-devel"
export TAG="devel-latest"
export DOMAIN_HOSTNAME_1="devel.oldshop.example"
export DOMAIN_HOSTNAME_2="devel.oldshop.example.sk"
export DOMAIN_COUNT=2

# The switched off components do not need them
unset STOREFRONT_TAG RABBITMQ_DEFAULT_USER RABBITMQ_DEFAULT_PASS RABBITMQ_IP_WHITELIST MESSENGER_TRANSPORT_DSN
