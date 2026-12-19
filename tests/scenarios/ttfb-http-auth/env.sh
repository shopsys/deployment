#!/bin/bash
# Scenario-specific overrides (defaults are in lib/default-env.sh)

export PROJECT_NAME="myproject-prod"
export DOMAIN_HOSTNAME_1="www.example.com"
export DOMAIN_HOSTNAME_2="www.example.com/cz"
export DOMAIN_COUNT=2

# Special characters in the credentials must be URL-encoded in the probe URL.
export HTTP_AUTH_CREDENTIALS='test@user:p@ss/w#rd?%1 +:x'
