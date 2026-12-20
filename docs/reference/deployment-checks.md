[Documentation](../../README.md#documentation) / [Reference](../../README.md#reference)

# Deployment checks

This page lists every check the deployment makes, the stage it runs in and how it ends.
The checks are grouped by the page that explains them, in the order of the documentation.

## Stages

Every check runs in one of these stages of the deployment.
The configuration check of the Validation stage prints nothing when everything is fine.
The Cluster check stage prints `Check Horizontal pod autoscalers of consumers [OK]` for a project with `deploy/consumers.yaml` and `Check TTFB probes [OK]` for the environment `prod` of a project that sources `deploy/parts/probes.sh`.

| Stage | When | A stop leaves |
| --- | --- | --- |
| Preparation | while the parts prepare the manifests (the `Prepare ...` lines) | nothing deployed |
| Validation | after the parts, before anything is deployed; a stop of the check of the configuration prints `The configuration cannot be deployed, nothing was deployed.` | nothing deployed |
| Cluster check | the namespace and its secrets (registry, HTTP auth, API keys) are prepared and the cluster is asked in dry runs, before the crons are locked | the namespace and some of its secrets prepared, nothing of the application changed; the secret of the registry is deleted before it is created, so a failed creation leaves the namespace without it |
| Deployment | the crons are locked, the application is migrated, the new version is applied and waited for | the crons locked; a failed migration restarts the cron pod and turns the maintenance page off, a stop after the migration leaves the application migrated, the new version partly applied and the maintenance page on when the migration turned it on |
| End | after the maintenance page is turned off: the check of the websites, the report of leftover resources | the new version deployed |

## Overview

See [Overview](../getting-started/overview.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| The configuration of the migration cannot be applied | Deployment | Stops | `Apply configuration` |
| The cron cannot be applied | Deployment | Stops | `Deploy new cron container` |
| The cron pod cannot be restarted after a failed migration | Deployment | Skips the restart | `Restore previous cron container` |
| The crons cannot be locked | Deployment | Stops | `Lock crons to prevent run next iteration` |
| The maintenance page cannot be turned off | Deployment | Stops | `Disable maintenance page` |
| The maintenance page cannot be turned off after a failed migration | Deployment | Skips turning it off | `Disable Maintenance page if exists` |
| The migration job fails | Deployment | Stops after restarting the cron pod and turning the maintenance page off | `Waiting for migrate application` |
| The new PHP-FPM or Storefront pods do not become ready | Deployment | Stops | `Waiting for start new PHP-FPM and Storefront container (In case of fail you need to manually check what is state of application)` |
| The new PHP-FPM pods do not become ready while the Storefront is switched off | Deployment | Stops | `Waiting for start new PHP-FPM container (In case of fail you need to manually check what is state of application)` |
| The previous migration job cannot be deleted | Deployment | Skips the deletion | `Delete previous migration pod` |
| The running cron jobs cannot be waited for | Deployment | Stops | `Waiting until all cron instances are done` |
| The webserver cannot be applied | Deployment | Stops | `Deploy Webserver and PHP-FPM container` |
| Clearing the cache of the Storefront fails | End | Warns | `Clean storefront cache (queries and translations)` |
| Deleting the old Redis keys fails | End | Warns | `Clean old redis keys` |
| The non-blocking tasks after the deployment fail | End | Warns | `Run non-blocking post-deploy tasks` |

## Installation

See [Installation](../getting-started/installation.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A part needs a variable that is empty | Preparation | Stops | `Variable <name> is not set` |
| `CONFIG_DIRECTORY` is not a directory relative to the application | Preparation | Stops | `CONFIG_DIRECTORY has to be a directory relative to the application (e.g. app/config), "<value>" given` |
| `domains_urls.yaml.dist` is not in `CONFIG_DIRECTORY` | Preparation | Stops | `<directory>/domains_urls.yaml.dist (or .yml.dist) of the application does not exist, set CONFIG_DIRECTORY to the directory of the configuration of the application` |
| `PROJECT_NAME` has no dash | Preparation | Stops | `PROJECT_NAME must contain a dash to separate project and environment` |
| `deploy/parts/deploy.sh` needs a variable that is empty | Validation | Stops | `Variable <name> is not set` |
| The namespace cannot be created, for example because it exists already | Cluster check | Skips the creation | `Create namespace` |
| The previous secret of the image registry cannot be deleted, for example because it does not exist | Cluster check | Skips the deletion | `Delete secret for docker registry` |
| The private key of the FE API cannot be generated | Cluster check | Stops | `Create Private Key for FE API` |
| The public key of the FE API cannot be generated | Cluster check | Stops | `Create Public Key for FE API` |
| The secret of the image registry cannot be created | Cluster check | Stops | `Create new secret for docker registry` |
| The secret with the keys of the FE API cannot be created | Cluster check | Stops | `Create secret with generated keys for FE API` |

## Structure of deploy-project.sh

See [Structure of deploy-project.sh](../getting-started/deploy-project.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A variable listed in `VARS` is empty | Preparation | Stops | `Variable <name> is not set` |
| A placeholder in an image is not replaced | Validation | Stops | `The images of the <configuration> contain placeholders that were not replaced: <placeholders>.` |
| A placeholder outside the images is not replaced | Validation | Warns | `The <configuration> contains placeholders that were not replaced: <placeholders>.` |

## Add and remove domains

See [Add and remove domains](../guides/domains.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A website answers with a status other than 200 or 401 | End | Stops | `Check if website is running (<hostname>)` |
| A website answers with the status 401 | End | Skips the website | `URL could not be checked due to custom HTTP auth.` |

## Restrict access to the domains

See [Restrict access to the domains](../guides/access.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| The secret of the HTTP auth cannot be created | Cluster check | Stops | `Create or update secret for http auth` |

## Pass environment variables to the containers

See [Pass environment variables to the containers](../guides/environment-variables.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A container listed in an array of extra containers is not in its manifest | Preparation | Stops | `<array> contains "<item>", but the manifest "<manifest>" has no container or init container named "<container>" in spec.template.spec` |
| A manifest listed in an array of extra containers does not exist | Preparation | Stops | `<array> contains "<item>", but the manifest "<manifest>" does not exist (the path is relative to orchestration/kubernetes/)` |
| A manifest listed in an array of extra containers has an unquoted placeholder | Preparation | Stops | `<array> contains "<item>", but the manifest "<manifest>" contains an unquoted placeholder, quote it (e.g. image: "{{TAG}}")` |
| A variable has an empty value | Preparation | Skips the variable | `Variable '<name>' couldn't be set because it's empty` |
| A variable listed for an extra container is not defined | Preparation | Stops | `<array> contains "<item>", but the variable "<name>" is not defined in <map>` |
| An array of extra containers is declared after `deploy/parts/environment-variables.sh` | Preparation | Stops | `<array> was not processed, define it before deploy/parts/environment-variables.sh of the package is loaded` |

## Configure the components

See [Configure the components](../guides/components.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A component switch is not `1` or `0` | Preparation | Stops | `<COMPONENT>_ENABLED has to be 1 (the component is deployed) or 0 (it is not), "<value>" given` |
| A patch patches only resources that are not deployed | Preparation | Skips the patch | `orchestration/kubernetes/patches/<directory>/<file> is not applied, it patches resources that are not deployed: <resources>` |
| A patch patches resources that are not deployed together with other resources | Preparation | Stops | `orchestration/kubernetes/patches/<directory>/<file> patches resources that are not deployed (<resources>) together with other resources, it can be applied only as a whole.` |
| RabbitMQ is switched off | Preparation | Skips the part | `Prepare RabbitMQ management domain` |
| The RabbitMQ management has no hostname | Preparation | Skips the management `Ingress` | `The RabbitMQ management is not published, its Ingress has no hostname: source deploy/parts/domain-rabbitmq-management.sh before deploy/parts/kubernetes-variables.sh to publish it` |
| `USING_STOREFRONT` is set | Preparation | Warns | `USING_STOREFRONT is not used anymore, remove it (STOREFRONT_ENABLED=0 switches the Storefront off).` |
| `USING_STOREFRONT=false` is set while the Storefront is switched on | Preparation | Warns | `USING_STOREFRONT is not used anymore, the Storefront is deployed.` |
| A kustomization deploys a resource of a switched off component | Validation | Stops | `<COMPONENT>_ENABLED=0, but the <configuration> still deploys <resource> (e.g. an overridden kustomization.yaml listing it under another path, or a manifest of the project).` |
| A kustomization deploys the RabbitMQ management `Ingress` without a hostname | Validation | Stops | `The <configuration> contains the RabbitMQ management Ingress (rabbitmq-domain) without a hostname, it would be a catch-all of the ingress class.` |
| Environment variables point at a switched off Gotenberg | Validation | Warns | `GOTENBERG_ENABLED=0, but the environment variables <names> point at the Gotenberg of the project (the host gotenberg), which is not deployed.` |
| Environment variables point at a switched off RabbitMQ | Validation | Warns | `RABBITMQ_ENABLED=0, but the environment variables <names> point at the RabbitMQ of the project (the host rabbitmq), which is not deployed.` |
| The webserver kustomization refers to a switched off Storefront | Validation | Warns | `STOREFRONT_ENABLED=0, but the kustomization webserver refers to storefront:3000 (e.g. an upstream in orchestration/kubernetes/configmap/nginx.yaml).` |
| The namespace holds resources of earlier deployments that this deployment does not apply | End | Warns | `The namespace still contains resources of earlier deployments that this deployment does not deploy:` |

## Declare consumers

See [Declare consumers](../guides/consumers.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A consumer has an invalid name | Preparation | Stops | `Consumer name must match ^[a-z0-9]([a-z0-9-]{0,52}[a-z0-9])?$ (lowercase, starting and ending with a letter or digit, at most 54 characters), got '<name>'` |
| A consumer has an unknown key | Preparation | Stops | `Consumer '<name>': unknown key '<key>', allowed are name, transports, replicas and autoscaling` |
| A consumer has an unknown key in `autoscaling` | Preparation | Stops | `Consumer '<name>': unknown key 'autoscaling.<key>', allowed are minReplicas, maxReplicas, threshold and queues` |
| A consumer name is declared more than once | Preparation | Stops | `Consumer names must be unique across deploy/consumers.yaml, DEFAULT_CONSUMERS and orchestration/kubernetes/deployments, declared more than once:` |
| A transport or queue name is invalid | Preparation | Stops | `Consumer '<name>': transport or queue name must be a string (quote a number or a boolean) matching ^[A-Za-z0-9]([A-Za-z0-9_.-]{0,61}[A-Za-z0-9])?$, got '<value>'` |
| `autoscaling` is not a map | Preparation | Stops | `Consumer '<name>': autoscaling must be a map with minReplicas, maxReplicas, threshold and optional queues, got '<value>'` |
| `autoscaling.maxReplicas` is not an integer | Preparation | Stops | `Consumer '<name>': autoscaling.maxReplicas must be an integer greater than autoscaling.minReplicas, got '<value>'` |
| `autoscaling.maxReplicas` is not greater than `autoscaling.minReplicas` | Preparation | Stops | `Consumer '<name>': autoscaling.maxReplicas (<value>) must be greater than autoscaling.minReplicas (<value>)` |
| `autoscaling.minReplicas` is not a non-negative integer | Preparation | Stops | `Consumer '<name>': autoscaling.minReplicas must be a non-negative integer (0 needs the HPAScaleToZero feature gate on the cluster), got '<value>'` |
| `autoscaling.queues` is not a non-empty list | Preparation | Stops | `Consumer '<name>': autoscaling.queues must be a non-empty list (or omitted to use transports)` |
| `autoscaling.threshold` is not a positive integer | Preparation | Stops | `Consumer '<name>': autoscaling.threshold must be a positive integer of ready messages per pod, got '<value>'` |
| `deploy/consumers.yaml` cannot be read | Preparation | Stops | `deploy/consumers.yaml cannot be read:` |
| `deploy/consumers.yaml` cannot be validated | Preparation | Stops | `deploy/consumers.yaml cannot be validated` |
| `deploy/consumers.yaml` does not declare a non-empty list of consumers | Preparation | Stops | `deploy/consumers.yaml must declare a non-empty list of consumers (each with name, transports, replicas) under the consumers key` |
| `deploy/consumers.yaml` does not exist | Preparation | Skips the consumers | `Prepare Consumers` |
| `deploy/parts/consumers.sh` is sourced after `deploy/parts/environment-variables.sh` | Preparation | Stops | `consumers.sh must be sourced before environment-variables.sh in deploy-project.sh` |
| `replicas` is not a non-negative integer | Preparation | Stops | `Consumer '<name>': replicas must be a non-negative integer, got '<value>'` |
| `transports` is not a non-empty list | Preparation | Stops | `Consumer '<name>': transports must be a non-empty list` |
| `deploy/consumers.yaml` exists, but `deploy/parts/consumers.sh` is not sourced | Validation | Stops | `deploy/consumers.yaml exists, but deploy/parts/consumers.sh was not sourced, so its consumers would not be deployed.` |

## Autoscale consumers by queue backlog

See [Autoscale consumers by queue backlog](../guides/consumer-autoscaling.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| `ENABLE_CONSUMER_AUTOSCALING` is not `true` or `false` | Preparation | Stops | `ENABLE_CONSUMER_AUTOSCALING must be true or false, got '<value>'` |
| Consumers are autoscaled while RabbitMQ is switched off | Validation | Warns | `RABBITMQ_ENABLED=0, but consumers are autoscaled by the backlog of the queues of the RabbitMQ of the project, which is not deployed.` |
| The cluster refuses the autoscalers of consumers, their listing or their deletion | Cluster check | Stops | `Check Horizontal pod autoscalers of consumers` |
| The autoscalers of consumers that are not autoscaled any more cannot be deleted | Deployment | Stops | `Delete Horizontal pod autoscalers of consumers no longer autoscaled` |

## Autoscale PHP-FPM and the Storefront

See [Autoscale PHP-FPM and the Storefront](../guides/autoscaling.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| The autoscaler of PHP-FPM cannot be applied | Deployment | Stops | `Deploy Horizontal pod autoscaler for Backend` |
| The autoscaler of the Storefront cannot be applied | Deployment | Stops | `Deploy Horizontal pod autoscaler for Storefront` |
| The previous autoscaler of PHP-FPM cannot be deleted | Deployment | Skips the deletion | `Delete previous Horizontal pod autoscaler for Backend` |
| The previous autoscaler of the Storefront cannot be deleted | Deployment | Skips the deletion | `Delete previous Horizontal pod autoscaler for Storefront` |

## Customize the manifests

See [Customize the manifests](../guides/customizing-manifests.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A directory in `patches/` or `resources/` is not named after a kustomization | Preparation | Stops | `Directory orchestration/kubernetes/<patches-or-resources>/<directory> is not named after a kustomization, use one of: <kustomizations>` |
| A file in `patches/` or `resources/` is not a `.yaml` or `.yml` manifest | Preparation | Stops | `File orchestration/kubernetes/<patches-or-resources>/<path> is not a .yaml or .yml manifest (files and directories starting with a dot are ignored)` |
| A file in `patches/` or `resources/` is outside a directory | Preparation | Stops | `File orchestration/kubernetes/<patches-or-resources>/<file> has to be placed into a directory named after a kustomization: <kustomizations>` |
| A kustomization with patches or resources of the project cannot be built | Preparation | Stops | `The patches and resources of the project cannot be applied to the kustomization <kustomization>:` |
| A patch changes the first container of the PHP-FPM or cron pod | Preparation | Stops | `The patches of the project make "<container>" the first container of the <deployment> deployment instead of "<container>", which the deployment runs its commands in.` |
| A kustomization that is deployed cannot be built | Validation | Stops | `The kustomization <kustomization> cannot be built:` |

## Monitor the time to first byte

See [Monitor the time to first byte](../guides/ttfb-monitoring.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A probe path is a URL | Preparation | Warns, skips the probe | `the value of the probe type "<type>" is a URL, a path on the domain of <name> is expected - skipped` |
| A probe type is invalid | Preparation | Warns, skips the probe | `invalid probe type "<type>" (only letters and digits optionally separated by single hyphens are allowed, at most 58 characters) - skipped` |
| `deploy/parts/probes.sh` is sourced before `deploy/parts/kubernetes-variables.sh` | Preparation | Stops | `deploy/parts/probes.sh has to be sourced after deploy/parts/kubernetes-variables.sh (right before deploy/parts/deploy.sh)` |
| The environment is not `prod` | Preparation | Skips the probes | `Prepare TTFB probes the probes are deployed only to the environment prod, this one is <environment>` |
| The probe template is missing | Preparation | Warns, skips every probe | `probe template <path> not found - skipping all TTFB probes` |
| The probed domain has HTTP auth, but `HTTP_AUTH_CREDENTIALS` is empty | Preparation | Warns, skips every probe | `HTTP auth is active for <name> but HTTP_AUTH_CREDENTIALS is not set - skipping all TTFB probes` |
| The probes are switched off | Preparation | Skips the probes | `Prepare TTFB probes switched off by TTFB_PROBES_ENABLED=0` |
| The variable named in `TTFB_PROBES_DOMAIN` is empty | Preparation | Warns, skips every probe | `domain variable <name> is not set - skipping all TTFB probes` |
| `TTFB_PROBES` is not an associative array | Preparation | Stops | `TTFB_PROBES has to be an associative array (declare -A TTFB_PROBES=(...))` |
| `TTFB_PROBES_DOMAIN` is not the name of a variable | Preparation | Warns, skips every probe | `TTFB_PROBES_DOMAIN has to be the name of the variable with the domain (e.g. DOMAIN_HOSTNAME_2), "<value>" is not a name of a variable - skipping all TTFB probes` |
| `TTFB_PROBES_ENABLED` is not `1` or `0` | Preparation | Stops | `TTFB_PROBES_ENABLED has to be 1 (the component is deployed) or 0 (it is not), "<value>" given` |
| Two probe types differ only in letter case | Preparation | Stops | `probe types "<type>" and "<type>" differ only in letter case and would both create the probe ttfb-<lowercased-type> - rename or remove one of them` |
| `TTFB_PROBES` is changed after `deploy/parts/probes.sh` is sourced, unless `TTFB_PROBES_ENABLED=0` | Validation | Stops | `TTFB_PROBES was changed after deploy/parts/probes.sh was sourced, so the deployed probes would not match it.` |
| `TTFB_PROBES` is set, but `deploy/parts/probes.sh` is not sourced, unless `TTFB_PROBES_ENABLED=0` | Validation | Stops | `TTFB_PROBES is set, but deploy/parts/probes.sh was not sourced, so the probes would not be deployed.` |
| A probe created by other means measures the same series as a generated probe | Cluster check | Warns | `<probe> was not created by this package and measures the same series as <probe> (<series>), the page is measured twice until <probe> is deleted` |
| A probe created by the package changes its series | Cluster check | Warns | `<probe> changes from "<series>" to "<series>", its metrics start as new series` |
| A probe taken over loses a label of the object | Cluster check | Warns | `<probe> loses <labels> (set by its last kubectl apply, the generated probe does not have it).` |
| A probe taken over would change its series | Cluster check | Stops | `<probe> would change from "<series>" to "<series>" and its metrics would start as new series.` |
| A probe taken over would lose a label of its target or its relabelings | Cluster check | Stops | `<probe> would lose <fields> (set by its last kubectl apply, the generated probe does not have it) and its metrics would start as new series.` |
| The cluster refuses the listing or the deletion of the probes while no probe is generated | Cluster check | Skips the check | `Check TTFB probes` |
| The cluster refuses the probes, their listing or their deletion | Cluster check | Stops | `Check TTFB probes` |
| The last applied configuration of a probe taken over cannot be read | Cluster check | Warns | `the last applied configuration of <probe> cannot be read, what the probe loses by being taken over was not checked` |
| A configured probe was not generated | Deployment | Skips the deletion of the probes that are not configured | `Delete TTFB probes that are no longer configured some TTFB probes were not generated, see the warnings above` |
| The probes that are not configured cannot be deleted | Deployment | Skips the deletion | `Delete TTFB probes that are no longer configured` |

## Serve the domains through Cloudflare only

See [Serve the domains through Cloudflare only](../guides/cloudflare.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| `render_ingress` gets an index that is not a domain of `DOMAINS` | Preparation | Stops | `add_cloudflare_origin_guard: "<index>" is not an index of a domain in DOMAINS` |

## Notify Slack about deployments

See [Notify Slack about deployments](../guides/slack-notifications.md).

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| `pip install requests` fails | Preparation | Warns | `pip install requests for the Slack notifications failed, the result of the deployment is not affected` |
| `pip` is not available | Preparation | Warns | `pip is not available, requests for the Slack notifications was not installed` |
| A request to Slack fails | Cluster check | Warns | `Error: the request to Slack failed (<ExceptionType>)` |
| `python` is not available | Cluster check | Warns | `python is not available, the Slack notification was not sent` |
| Slack answers without JSON | Cluster check | Warns | `Error: Slack answered with the HTTP status <code> and not with JSON` |
| Slack refuses the start message | Cluster check | Warns | `Error: <error of Slack>` |
| `SLACK_CHANNEL` is set, but `SLACK_TOKEN` is not | Cluster check | Warns, posts nothing | `Error: Missing env variables SLACK_TOKEN or SLACK_CHANNEL` |
| The GitLab API does not tell the commit of the last deployment of the environment `production` | Cluster check | Skips the list of changes | `The list of changes is left out of the Slack message: <reason>` |
| The notification fails, for example `python` cannot run the script | Cluster check | Warns | `Slack notification failed, the result of the deployment is not affected` |
| The Python module `requests` is not installed | Cluster check | Warns, posts nothing | `Error: The Python module requests is not installed (pip install requests)` |
| The script of the notification raises an exception | Cluster check | Warns | `Error: The Slack notification failed: <ExceptionType>: <message>` |
| A request to Slack fails | End | Warns | `Error: the request to Slack failed (<ExceptionType>)` |
| `python` is not available | End | Warns | `python is not available, the Slack notification was not sent` |
| Slack refuses the end message | End | Warns | `Error: <error of Slack>` |
| The notification fails, for example `python` cannot run the script | End | Warns | `Slack notification failed, the result of the deployment is not affected` |

## Related pages

- [Overview](../getting-started/overview.md): the stages of a deployment
- [Variables](variables.md): the variables the checks refer to
- [Resources that are no longer deployed](leftover-resources.md): the report at the end
