# Kubernetes deployment of Shopsys Platform

The package `shopsys/deployment` deploys a Shopsys Platform application to Kubernetes with bash, `yq` and `kustomize`.
A project installs it with Composer, copies `deploy-project.sh` to `deploy/deploy-project.sh` in its application root and runs it from a GitLab CI job.

## What is deployed

- **PHP-FPM and nginx**: the application behind one ingress per domain
- **Storefront**: the Next.js frontend, can be switched off
- **Redis**: the cache of the application
- **RabbitMQ**: the message broker and its management, can be switched off
- **Gotenberg**: the generator of PDF files, can be switched off
- **Cron and consumers**: the scheduled jobs and the workers of the message queues, optionally autoscaled
- **Migration job**: the database and search migrations of every deployment
- **TTFB probes**: Prometheus probes of the time to first byte of selected pages, optional

See [Overview](docs/getting-started/overview.md) for how a deployment runs.

## Quick start

1. Install the package and copy the files of the project, see [Installation](docs/getting-started/installation.md).
2. Add the deploy jobs to `.gitlab-ci.yml`, see [Installation](docs/getting-started/installation.md).
3. Set the CI/CD variables, see [Installation](docs/getting-started/installation.md).
4. Declare the domains, the environment variables and the parts in `deploy-project.sh`, see [Structure of deploy-project.sh](docs/getting-started/deploy-project.md).
5. Run the first deployment with `FIRST_DEPLOY=1`, then set `FIRST_DEPLOY=0`, see [Installation](docs/getting-started/installation.md) (a production environment needs `RUNNING_PRODUCTION=0` for it).

## Documentation

Start with getting started and read it in order, each guide covers one task, the reference lists everything in one place.

### Getting started

- [Overview](docs/getting-started/overview.md): what the package deploys, how a deployment runs and the terms
- [Installation](docs/getting-started/installation.md): install the package, set up GitLab CI and the CI/CD variables, deploy for the first time
- [Structure of deploy-project.sh](docs/getting-started/deploy-project.md): the declarations, the parts and their order

### Guides

- [Add and remove domains](docs/guides/domains.md): add, remove or launch only some of the domains
- [Restrict access to the domains](docs/guides/access.md): set the HTTP auth, the IP whitelist and the MCP ingress
- [Pass environment variables to the containers](docs/guides/environment-variables.md): give your own variables to the containers
- [Configure the components](docs/guides/components.md): switch off the Storefront, RabbitMQ or Gotenberg, set the images, publish the RabbitMQ management
- [Add cron instances](docs/guides/cron.md): run more cron instances
- [Declare consumers](docs/guides/consumers.md): declare the consumers in `DEFAULT_CONSUMERS` or `deploy/consumers.yaml`
- [Autoscale consumers by queue backlog](docs/guides/consumer-autoscaling.md): scale the consumers by the backlog of their queues, also to zero
- [Autoscale PHP-FPM and the Storefront](docs/guides/autoscaling.md): scale PHP-FPM and the Storefront by the CPU
- [Customize the manifests](docs/guides/customizing-manifests.md): patch, add or override the manifests of the package
- [Monitor the time to first byte](docs/guides/ttfb-monitoring.md): measure selected pages by Prometheus probes
- [Serve the domains through Cloudflare only](docs/guides/cloudflare.md): refuse the requests that bypass Cloudflare
- [Notify Slack about deployments](docs/guides/slack-notifications.md): post the start and the end of a deployment to Slack
- [Run background jobs on selected nodes](docs/guides/node-placement.md): place cron and consumers by taints and labels of nodes

### Reference

- [Variables](docs/reference/variables.md): every variable with its default and where it is set
- [Deployment checks](docs/reference/deployment-checks.md): what the deployment checks and how it ends
- [Resources that are no longer deployed](docs/reference/leftover-resources.md): what stays in the namespace and what is deleted

## Upgrading

Follow [UPGRADE.md](UPGRADE.md) when you upgrade the package to a new version.

## Contributing

- [tests/README.md](tests/README.md): how the package is tested with scenarios and a simulated deployment
- [.claude/skills/deployment-docs/SKILL.md](.claude/skills/deployment-docs/SKILL.md): how the documentation is written
