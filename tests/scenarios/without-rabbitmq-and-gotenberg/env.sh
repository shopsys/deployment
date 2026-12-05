#!/bin/bash
# Scenario-specific overrides (defaults are in lib/default-env.sh)

export PROJECT_NAME="myproject-production"
export DOMAIN_HOSTNAME_1="www.example.com"
export DOMAIN_COUNT=1

# RabbitMQ is not deployed
unset RABBITMQ_DEFAULT_USER RABBITMQ_DEFAULT_PASS RABBITMQ_IP_WHITELIST
