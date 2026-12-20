# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is the Shopsys Platform deployment package - a library that simplifies Kubernetes deployment for Shopsys Platform e-commerce applications. It provides deployment scripts, Kubernetes manifests, and configuration tools for orchestrating deployments in production and development environments.

## Common Commands

### In this repository

Run the test scenarios (manifest generation and a simulated deployment with stubbed `kubectl`, see `tests/README.md`):
```bash
docker run --rm --user "$(id -u):$(id -g)" -v "$(pwd)":/workspace -w /workspace shopsys/kubernetes-buildpack:2.0 ./tests/run-tests.sh
```

Check the documentation and a branch before a pull request:
```bash
.claude/skills/deployment-docs/scripts/check-docs.sh
.claude/skills/deployment-pull-request/scripts/check-pr.sh
```

Subagents cannot run `kubectl` or `helm` in this repository: a `PreToolUse` hook (`.claude/hooks/block-kube-for-subagents.sh`, registered in `.claude/settings.json`) denies such a Bash call, because the kubeconfig of a developer's machine may point at a production cluster. The tests use a stand-in `kubectl`, so they are the way to run the deployment from a subagent. The one exception is `deployment-k8s-researcher`, which may run the read-only `kubectl` commands the hook lists (`get`, `describe`, `top` and a few more, never the resource kind Secret; `helm` stays blocked). A second hook (`.claude/hooks/limit-grafana-api-for-subagents.sh`) limits `grafana_api_request` for subagents to reading. The hooks do not restrict the main conversation; take care that `kubectl` there uses the cluster of the current context.

### In a project that uses the package

These run in the CI of a project, with its own `deploy/deploy-project.sh` (see `docs/getting-started/deploy-project.md`), never in this repository:
```bash
./deploy/deploy-project.sh merge    # prepare the Kubernetes manifests, in the application image
./deploy/deploy-project.sh deploy   # deploy; FIRST_DEPLOY=1 for the first deployment of an environment
DISPLAY_FINAL_CONFIGURATION=1 ./deploy/deploy-project.sh deploy   # print the generated configuration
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

- `deployment-docs`: `README.md` (the index), the pages in `docs/getting-started`, `docs/guides` and `docs/reference`, and the references to them from `deploy/`. Messages printed by `deploy/` link the pages by URL (`https://github.com/shopsys/deployment/blob/HEAD/docs/guides/consumers.md`), comments in it refer to them by path, never to README sections. A change of a feature, a variable, a check or a message is finished only with its pages updated; a change of the internals that a project does not configure (probes, timeouts, defaults of the manifests) gets no page, only its upgrade note. `scripts/check-docs.sh` checks the pages.
- `deployment-upgrade-notes`: the notes in `UPGRADE.md`, whether a change needs one and what it holds.
- `deployment-pull-request`: branches, commits, titles, descriptions, opening a pull request, its CI check and its review threads. `scripts/check-pr.sh` checks the branch, the upgrade notes and the description before opening.

## Comments

Comment only what the code cannot say: a reason, a constraint or a trap. No comment that repeats its line, and none in `kubernetes/` explaining a value.

## Agents

The project subagents are in `.claude/agents/`. The main conversation designs a change with the user, delegates to these agents and opens the pull request. No agent talks to the user.

- `deployment-developer`: implements one specified feature or fix in `deploy/` and `kubernetes/` with its test scenarios, and reports what the pages need.
- `deployment-docs-writer`: writes the pages, the README index and the upgrade note of an implemented change, and checks them against the code.
- `deployment-reviewer`: reviews a commit range it did not write, for defects that break deployments or existing projects. It changes nothing.
- `deployment-test-auditor`: mutation testing of a committed change in a worktree of its own, reporting the mutations no scenario catches.
- `deployment-k8s-researcher`: answers one question about a component the package relies on (Kubernetes, kubectl, kustomize, yq, Prometheus Operator, ...) from three read-only sources, upstream documentation and source on the web, the clusters (Grafana and read-only `kubectl`) and the checkouts of projects that use the package, with versions and a source per claim.
