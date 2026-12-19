# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is the Shopsys Platform deployment package - a library that simplifies Kubernetes deployment for Shopsys Platform e-commerce applications. It provides deployment scripts, Kubernetes manifests, and configuration tools for orchestrating deployments in production and development environments.

## Common Commands

### Deployment Commands

Deploy to production:
```bash
./deploy/deploy-project.sh deploy
```

Merge configurations (prepare Kubernetes manifests):
```bash
./deploy/deploy-project.sh merge
```

### Development Workflow

1. **Before deployment**: Ensure all required environment variables are set in GitLab CI/CD
2. **First deployment**: Set `FIRST_DEPLOY=1` environment variable
3. **Continuous deployment**: Use `FIRST_DEPLOY=0` for subsequent deployments

### Testing & Validation

Run the test scenarios (manifest generation and a simulated deployment with stubbed `kubectl`, see `tests/README.md`):
```bash
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace shopsys/kubernetes-buildpack:2.0 ./tests/run-tests.sh
```

Check if deployment configuration is valid:
```bash
kubectl apply --dry-run=client -f kubernetes/namespace.yaml
```

View generated Kubernetes configurations:
```bash
DISPLAY_FINAL_CONFIGURATION=1 ./deploy/deploy-project.sh deploy
```

## High-Level Architecture

### Core Components

1. **Deployment Scripts** (`deploy/`)
   - `deploy-project.sh`: Main deployment entry point
   - `functions.sh`: Shared utility functions
   - `parts/`: Modular deployment components
     - `domains.sh`: Domain configuration
     - `environment-variables.sh`: Environment variable management
     - `deploy.sh`: Core deployment logic
     - `cron.sh`: Cron job configuration
     - `consumers.sh`: Consumer deployments and autoscalers from `deploy/consumers.yaml`
     - `autoscaling.sh`: Horizontal pod autoscaling of php-fpm and storefront
     - `probes.sh`: TTFB monitoring by Prometheus Operator `Probe` objects from `TTFB_PROBES`

2. **Kubernetes Manifests** (`kubernetes/`)
   - `deployments/`: Application deployments (webserver, php-fpm, redis, rabbitmq, gotenberg, storefront, cron)
   - `manifest-templates/`: Templates for generated manifests (consumer deployments and their autoscalers, TTFB probes)
   - `configmap/`: Configuration files for services
   - `services/`: Kubernetes service definitions
   - `kustomize/`: Kustomization overlays for different deployment scenarios

3. **Deployment Flow**
   - Validation of the configuration before anything is deployed (kustomize builds, unreplaced placeholders, switched off components, `deploy/consumers.yaml` or `TTFB_PROBES` without its part sourced)
   - Namespace creation and secret management
   - Check of the TTFB probes against the cluster (a dry run of the probes the cluster would refuse), before the crons are locked
   - Database migrations via temporary job pod
   - Rolling deployment of webserver/PHP-FPM containers
   - Storefront deployment (Next.js application, unless switched off)
   - Optional horizontal pod autoscaling
   - Health checks and maintenance mode management
   - Report of resources of earlier deployments that are no longer deployed (never deleted automatically, except the stale consumer autoscalers of a project with `deploy/consumers.yaml` and the TTFB probes no longer configured)

### Key Concepts

- **Optional Components**: The Storefront, RabbitMQ and Gotenberg can be switched off by `STOREFRONT_ENABLED=0`, `RABBITMQ_ENABLED=0`, `GOTENBERG_ENABLED=0` (see "Components that can be switched off" in `deploy/functions.sh`); the TTFB probes by `TTFB_PROBES_ENABLED=0` (see `deploy/parts/probes.sh`)
- **Multi-Domain Support**: Configure multiple domains via `DOMAIN_HOSTNAME_*` variables
- **Environment Separation**: Different configurations for production vs development
- **HTTP Auth**: Optional basic authentication for non-production environments
- **Consumer Workers**: Background job processing via RabbitMQ, declared in `DEFAULT_CONSUMERS` or in `deploy/consumers.yaml` (with optional autoscaling by queue backlog)
- **Slack Notifications**: Optional deployment status notifications

### Integration Points

- **GitLab CI/CD**: Primary deployment trigger
- **Docker Registry**: Image storage (supports GitLab Registry or GCR)
- **External Services**:
  - PostgreSQL database
  - Elasticsearch
  - S3-compatible storage
  - RabbitMQ message broker
  - Redis cache

### Customization

Override default Kubernetes manifests by placing custom versions in:
```
orchestration/kubernetes/
```

The deployment system will automatically use your custom manifests instead of the defaults. Strategic merge patches in `orchestration/kubernetes/patches/<kustomization>/` and additional manifests in `orchestration/kubernetes/resources/<kustomization>/` are added to the kustomizations without overriding them.

## Skills

The project skills are in `.claude/skills/`; read the one that fits before you start.

- `deployment-docs`: `README.md` (the index), the pages in `docs/getting-started`, `docs/guides` and `docs/reference`, and the references to them from `deploy/`. Messages printed by `deploy/` link the pages by URL (`https://github.com/shopsys/deployment/blob/HEAD/docs/guides/consumers.md`), comments in it refer to them by path, never to README sections. A change of a feature, a variable, a check or a message is finished only with its pages updated. `scripts/check-docs.sh` checks the pages.
- `deployment-upgrade-notes`: the notes in `UPGRADE.md`, whether a change needs one and what it holds.
- `deployment-pull-request`: branches, commits, titles, descriptions, opening a pull request, its CI check and its review threads. `scripts/check-pr.sh` checks the branch, the upgrade notes and the description before opening.
