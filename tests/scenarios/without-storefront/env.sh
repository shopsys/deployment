#!/bin/bash
# Scenario-specific overrides (defaults are in lib/default-env.sh)

export PROJECT_NAME="myproject-production"
export DOMAIN_HOSTNAME_1="www.example.com"
export DOMAIN_HOSTNAME_2="www.example.sk"
export DOMAIN_COUNT=2

# The Storefront is not deployed
unset STOREFRONT_TAG
