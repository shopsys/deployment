# Upgrade notes

## How to Upgrade

1. In `composer.json` upgrade `shopsys/deployment` to new version:
    ```diff
   - "shopsys/deployment": "~2.1.3",
   + "shopsys/deployment": "~3.0.0",
    ```
2. Run `composer update shopsys/deployment`
3. Check files in mentioned pull requests and if you have any of them extended in your project, apply changes manually

## Upgrade from v5.7.0 to v5.8.0

- consumers can be declared in `deploy/consumers.yaml` and autoscaled by RabbitMQ queue backlog, see [Consumers](README.md#consumers) ([#84](https://github.com/shopsys/deployment/pull/84))
  - `DEFAULT_CONSUMERS` keeps working unchanged, nothing changes for projects that do not adopt the file
  - to use it, source the new part in the `deploy()` function of `deploy-project.sh` before `environment-variables.sh` and move the consumer declaration from `DEFAULT_CONSUMERS` to the file:
    ```diff
        source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
    +   source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
        source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
    ```
  - the deploy fails before anything is deployed when the file exists and the part is not sourced (or is sourced too late), and when a consumer name is declared both in the file and in `DEFAULT_CONSUMERS` or in `orchestration/kubernetes/deployments`
  - the deploy account of a project adopting the file needs `list` and `delete` permissions on `horizontalpodautoscalers` in the project namespace, even on environments without autoscaling (autoscalers of consumers no longer autoscaled are deleted by the deploy)
  - the autoscaling is disabled by default, enable it per environment with `ENABLE_CONSUMER_AUTOSCALING=true` (when the file is present, any value other than `true` or `false` fails the deploy)
    - the cluster has to provide the external metric `rabbitmq_queue_backlog`, see [Enable consumer autoscaling](README.md#enable-consumer-autoscaling)
    - the first deploy after enabling it drops the autoscaled consumers to 1 replica until the autoscaler scales them by their queues
    - `autoscaling.minReplicas: 0` needs the `HPAScaleToZero` feature gate on the cluster, see [Scale a consumer to zero](README.md#scale-a-consumer-to-zero)
  - if your project has its own copy of `deploy/functions.sh` or `deploy/parts/deploy.sh`, update it (the autoscalers and the permissions are checked before the crons are locked, and the autoscalers no longer deployed are deleted before the configuration is applied)
- added support for TTFB monitoring via Prometheus Probe objects ([#70](https://github.com/shopsys/deployment/pull/70))
    - in your `deploy-project.sh` add `source "${DEPLOY_TARGET_PATH}/parts/probes.sh"` right before the `source` of `deploy.sh` (which is always last)
    - to enable probes, declare the `TTFB_PROBES` associative array in `deploy-project.sh` — see [README](README.md#enable-ttfb-monitoring-prometheus-probe) for configuration detail
    - every deployment now deletes `Probe` objects labeled as managed by this package that are no longer configured in `TTFB_PROBES`; the step is skipped when the cluster does not have the `Probe` CRD or the deploying account is not allowed to delete probes, and nothing is deleted when any configured probe was skipped with a warning

## Upgrade from v5.6.0 to v5.7.0

- with `USING_CLOUDFLARE=1` the domains refuse the requests that bypass Cloudflare (403) and no longer read the address of the visitor from the `CF-Connecting-IP` header, which could be forged, see [Configure Cloudflare](./README.md#configure-cloudflare) ([#94](https://github.com/shopsys/deployment/pull/94))
  - check the requirements on the ingress controller before you deploy
  - remove the server-snippet `real_ip_header CF-Connecting-IP;` from the ingresses of your project and add the refusal to those not rendered by `render_ingress`
  - whatever calls the origin directly (monitoring, integrations, MCP clients) gets 403, route it through Cloudflare or exclude the domain by `CLOUDFLARE_EXCLUDED_DOMAINS`
  - `CLOUDFLARE_IPS` is no longer used, remove it
  - if your project has its own copy of `deploy/parts/domains.sh`, update it
- consumers are added to the kustomizations also with bash 5.1 and older (e.g. application images based on Debian bullseye), where the deployment failed with ``sed: unterminated `s' command`` ([#95](https://github.com/shopsys/deployment/pull/95))
  - if your project has its own copy of `deploy/functions.sh`, update it

## Upgrade from v5.5.0 to v5.6.0

- a failed check of a running website at the end of the deployment reports the HTTP status code, the final URL, the timing and the response headers ([#92](https://github.com/shopsys/deployment/pull/92))
  - if your project has its own copy of `deploy/parts/deploy.sh`, update it
- the images of nginx, RabbitMQ and the Redis exporter can be changed by `NGINX_VERSION`, `RABBITMQ_VERSION` and `REDIS_EXPORTER_VERSION`, the same way as `REDIS_VERSION` and `GOTENBERG_VERSION`, see [Set custom versions of the images](./README.md#set-custom-versions-of-the-images) ([#93](https://github.com/shopsys/deployment/pull/93))
  - if your project has its own copy of `deploy/parts/kubernetes-variables.sh`, update it, otherwise the images are not set
- manifests of the package can be changed by patches placed into `orchestration/kubernetes/patches/<target>/` and new manifests added by `orchestration/kubernetes/resources/<target>/`, see [Patch a manifest or add a resource](./README.md#patch-a-manifest-or-add-a-resource) ([#89](https://github.com/shopsys/deployment/pull/89))
  - rewrite the manifests and kustomizations you override in your project to patches, so they get the later changes of the package
  - containers added by a patch get the environment variables by `ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` and `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS`, see [Environment variables of your containers](./README.md#environment-variables-of-your-containers)
  - if your project already has its own `orchestration/kubernetes/patches/` or `resources/` directory, move the files into the directory of their target and remove them from your `kustomization.yaml`
- `deploy/parts/environment-variables.sh` was rewritten, if your project has its own copy of it, update it ([#89](https://github.com/shopsys/deployment/pull/89))
- `deploy/parts/deploy.sh` was changed (among others it checks the configuration before it deploys anything, see [Checks before the deployment](./README.md#checks-before-the-deployment)), if your project has its own copy of it or patches it, update it ([#90](https://github.com/shopsys/deployment/pull/90))
- the RabbitMQ management ingress is deployed only when `deploy-project.sh` loads `deploy/parts/domain-rabbitmq-management.sh`, see [Publish the RabbitMQ management](./README.md#publish-the-rabbitmq-management) ([#90](https://github.com/shopsys/deployment/pull/90))
- the Storefront, RabbitMQ and Gotenberg can be switched off by `STOREFRONT_ENABLED=0`, `RABBITMQ_ENABLED=0` and `GOTENBERG_ENABLED=0`, see [Deploy without the Storefront, RabbitMQ or Gotenberg](./README.md#deploy-without-the-storefront-rabbitmq-or-gotenberg) ([#90](https://github.com/shopsys/deployment/pull/90))
  - if you changed `deploy/parts/deploy.sh` or a kustomization only to deploy without them, use the switches instead
- set `CONFIG_DIRECTORY` if your application keeps its configuration elsewhere than in `config/` (e.g. `app/config`) ([#90](https://github.com/shopsys/deployment/pull/90))

## Upgrade from v5.4.0 to v5.5.0

- upgraded nginx to version 1.31 to resolve HTTP/2 vulnerabilities CVE-2026-123007 and CVE-2026-123633 ([#87](https://github.com/shopsys/deployment/pull/87))

## Upgrade from v5.3.0 to v5.4.0

- added Gotenberg service for gift voucher PDF rendering ([#83](https://github.com/shopsys/deployment/pull/83))
  - if you override the `continuous-deploy`, `first-deploy` or `first-deploy-with-demo-data` kustomizations in your project, add the `gotenberg` deployment and service references to them manually

## Upgrade from v5.2.0 to v5.3.0

- set `MCP_IP_WHITELIST` to a comma-separated list of VPN egress IP addresses or CIDR ranges to restrict access to the MCP ingress; an empty value preserves the current publicly reachable MCP ingress

## Upgrade from v5.1.0 to v5.2.0

- the MCP server endpoints (`/_mcp`, `/mcp/oauth`, `/.well-known/oauth-authorization-server`, `/.well-known/oauth-protected-resource`) are now published through a separate `eshop-mcp` ingress without HTTP basic auth, so external MCP clients (e.g. Claude Code) can authenticate with their own Bearer token
  - the ingress is created for the first domain only and is rendered from the new `kubernetes/ingress/.ingress-mcp.yaml` template (can be overridden in `orchestration/kubernetes/ingress/` as usual)
  - set `MCP_INGRESS_ENABLED=0` to disable the ingress completely
  - be aware that the MCP paths are no longer covered by HTTP basic auth on non-production environments - they are protected by the application itself (Bearer token) or are public by the OAuth specification

## Upgrade from v5.0.0 to v5.1.0

- deploy script now automatically runs `build-deploy-part-3-non-blocking` Phing target after maintenance page is turned off, if available

## Upgrade from v4.6.1 to v5.0.0

- remove files that are already part of project-base by default ([#66](https://github.com/shopsys/deployment/pull/66))
- if your project does not include `nginx.yaml` file for Kubernetes deployment, you need to copy-paste the [file](https://github.com/shopsys/project-base/blob/HEAD/app/orchestration/kubernetes/configmap/nginx.yaml) from project-base repository into `app/orchestration/kubernetes/configmap/nginx.yaml` in your project

## Upgrade from v4.6.0 to v4.6.1

- fix redirects within imageResizer ([#68](https://github.com/shopsys/deployment/pull/68))

## Upgrade from v4.5.0 to v4.6.0

- upgraded nginx to version 1.29 ([#67](https://github.com/shopsys/deployment/pull/67))

## Upgrade from v4.4.0 to v4.5.0

- added gopay payment notification url handled by backend with fallback to storefront ([#65](https://github.com/shopsys/deployment/pull/65))

## Upgrade from v4.3.0 to v4.4.0

- yq was updated to the newest version ([#63](https://github.com/shopsys/deployment/pull/63))
  - If you are using `shopsys/kubernetes-buildpack:1.x` in your GitLab CI pipeline, update it to `shopsys/kubernetes-buildpack:2.0`

## Upgrade from v4.1.1 to v4.2.0

- improved nginx configuration ([#59](https://github.com/shopsys/deployment/pull/59))

## Upgrade from v4.1.0 to v4.1.1

- fix 403 error for cloudflare ingress in production ([#60](https://github.com/shopsys/deployment/pull/60))
- rabbitmq is now running on normal nodes ([#58](https://github.com/shopsys/deployment/pull/58))

## Upgrade from v4.0.11 to v4.1.0

- enabled setting domain with postfix in URL ([#57](https://github.com/shopsys/deployment/pull/57))

## Upgrade from v4.0.10 to v4.0.11

- Respect IP whitelisting and HTTP auth for not production environment ([#56](https://github.com/shopsys/deployment/pull/56))

## Upgrade from v4.0.9 to v4.0.10

- Upgrade RabbitMQ ([#55](https://github.com/shopsys/deployment/pull/55))

## Upgrade from v4.0.8 to v4.0.9

- Update allowed IP address pools in nginx.yaml for `location ~ ^/resolve-friendly-url` if you are using custom IP address pools in your cluster
- Added Cloudflare support ([#54](https://github.com/shopsys/deployment/pull/54))

## Upgrade from v4.0.7 to v4.0.8

- Remove CPU request limits ([#53](https://github.com/shopsys/deployment/pull/53))

## Upgrade from v4.0.6 to v4.0.7

- Horizontal autoscaler for PHP-FPM now checks only PHP-FPM container ([#49](https://github.com/shopsys/deployment/pull/49))
- Update resource requests and limits by best practices ([#50](https://github.com/shopsys/deployment/pull/50))
- Add tolerations to Cron, RabbitMQ and Consumers to be able to run only on selected nodes ([#51](https://github.com/shopsys/deployment/pull/51))

## Upgrade from v4.0.5 to v4.0.6

- prepare prometheus exporters for Redis and RabbitMQ ([#48](https://github.com/shopsys/deployment/pull/48))

## Upgrade from v4.0.4 to v4.0.5

- optimize cpu and memory resources ([#47](https://github.com/shopsys/deployment/pull/47))

## Upgrade from v4.0.3 to v4.0.4

- Follow redirects when checking if domains is running ([#46](https://github.com/shopsys/deployment/pull/46))

## Upgrade from v4.0.2 to v4.0.3

- Minor improvements ([#45](https://github.com/shopsys/deployment/pull/45))
  - Containers are pulled only if are not already downloaded
  - You can now define your custom rabbitmq URL by `RABBITMQ_DOMAIN_HOSTNAME` variable
  - Storefront autoscaling is now managed separately by `MIN_STOREFRONT_REPLICAS` and `MAX_STOREFRONT_REPLICAS` variables

## Upgrade from v4.0.1 to v4.0.2

- Optimize Redis configuration ([#44](https://github.com/shopsys/deployment/pull/44))

## Upgrade from v4.0.0 to v4.0.1

- Do not log notice messages after PHP-FPM starts ([#42](https://github.com/shopsys/deployment/pull/42))
- Refactor consumers logging and restarting ([#43](https://github.com/shopsys/deployment/pull/43))

## Upgrade from v3.3.4 to v4.0.0

- Upgrade manifests for newer versions of kubernetes ([#39](https://github.com/shopsys/deployment/pull/39))
- upgrade rabbitmq ingress manifest ([#40](https://github.com/shopsys/deployment/pull/40))
- enable logging for consumers ([#41](https://github.com/shopsys/deployment/pull/41))

## Upgrade from v3.3.3 to v3.3.4

- Check all domains at the end of deploy process ([#37](https://github.com/shopsys/deployment/pull/37))

## Upgrade from v3.3.2 to v3.3.3

- Fix problems with deployment ([#35](https://github.com/shopsys/deployment/pull/35))

## Upgrade from v3.3.1 to v3.3.2

- Redis was upgraded to version 7.4-alpine ([#34](https://github.com/shopsys/deployment/pull/34))
    - If you are using older Redis version then define `REDIS_VERSION='redis:7.0-alpine'` with using version in your `deploy-project.sh` file

## Upgrade from v3.3.0 to v3.3.1

- Finding running container for after deploy tasks is fixed ([#33](https://github.com/shopsys/deployment/pull/33))

## Upgrade from v3.2.9 to v3.3.0

- Cron can run under Alpine Linux ([#31](https://github.com/shopsys/deployment/pull/31))

## Upgrade from v3.2.7 to v3.2.9

- Added routes to Nginx ([Commit](https://github.com/shopsys/deployment/commit/5b378a3ee1131fed8ac2821158f03f667db19dcb))
- `RunAsUser` was removed from Kubernetes manifests ([#30](https://github.com/shopsys/deployment/pull/30))

## Upgrade from v3.2.6 to v3.2.7

- upgraded PHP-FPM and Nginx configuration ([#29](https://github.com/shopsys/deployment/pull/29))
  - If you are using `shopsys/kubernetes-buildpack:1.1` in your Gitlab CI pipeline, update it to `shopsys/kubernetes-buildpack:1.2`
  - This upgrade will work only with kubectl client in version 1.25+ (Upgraded in `shopsys/kubernetes-buildpack:1.2`)

## Upgrade from v3.2.5 to v3.2.6

- blocked dynamic content on CDN now returns 403 code ([#27](https://github.com/shopsys/deployment/pull/27))

## Upgrade from v3.2.4 to v3.2.5

- returns only static content from vshosting CDN ([#25](https://github.com/shopsys/deployment/pull/25))

## Upgrade from v3.2.3 to v3.2.4

- nginx app location for customer uploaded file added ([#21](https://github.com/shopsys/deployment/pull/21))

## Upgrade from v3.2.2 to v3.2.3

- implemented script to send slack notification about deployment process ([#23](https://github.com/shopsys/deployment/pull/23))
- updated fpm workers and set terminate timeout ([#24](https://github.com/shopsys/deployment/pull/24))

## Upgrade from v3.2.1 to v3.2.2

- upgraded nginx to version 1.27.0 ([#21](https://github.com/shopsys/deployment/pull/21))

## Upgrade from v3.2.0 to v3.2.1

- consumer manifests are created properly for the first deploy ([#20](https://github.com/shopsys/deployment/pull/20))

## Upgrade from v3.1.0 to v3.2.0

- upgraded PHP-FPM and Nginx configuration ([#19](https://github.com/shopsys/deployment/pull/19))

## Upgrade from v3.0.4 to v3.1.0

- added social-network url for redirecting to backend ([#17](https://github.com/shopsys/deployment/pull/17))

## Upgrade from v3.0.3 to v3.0.4

- Warmup Symfony cache after start php container ([#18](https://github.com/shopsys/deployment/pull/18))

## Upgrade from v3.0.0 to v3.0.1

- fix incorrect order of redirect requests ([#15](https://github.com/shopsys/deployment/pull/15))

## Upgrade from v2.1.3 to v3.0.0

- refactor working with whitelisted IP addresses ([#11](https://github.com/shopsys/deployment/pull/11))
- fix redirect chain ([#12](https://github.com/shopsys/deployment/pull/12))
- correctly call self domain from container ([#13](https://github.com/shopsys/deployment/pull/13))
- improve configuration for Redis ([#14](https://github.com/shopsys/deployment/pull/14))

## Upgrade from v2.1.2 to v2.1.3

- added security headers for more safety ([#10](https://github.com/shopsys/deployment/pull/10))

## Upgrade from v2.1.1 to v2.1.2

- update your `deploy-project.sh` to properly deploy consumer manifests ([#9](https://github.com/shopsys/deployment/pull/9/files))

## Upgrade from v2.1.0 to v2.1.1

- check your custom `orchestration/kubernetes/kustomize/migrate-application/first-deploy/kustomization.yaml` file and update accordingly to the https://github.com/shopsys/deployment/commit/868bcb19e703170a15384504c5f1a2477be77c33

## Upgrade from v2.0.1 to v2.1.0

- clear Redis cache only once instead of at every container start ([#7](https://github.com/shopsys/deployment/pull/7/files))
    - phing target `clean-redis-storefront` is available from shopsys/framework v14.0.0

## Upgrade from v1.1.0 to v2.0.1

- use image proxy for images ([#5](https://github.com/shopsys/deployment/pull/5) and [#6](https://github.com/shopsys/deployment/pull/6))
    - the [`@imageResizer` PHP script](https://github.com/shopsys/shopsys/blob/14.0/project-base/app/web/imageResizer.php) is available from shopsys/project-base v14.0.0
    - be sure to verify the images redirection regex matches your application settings
        - all the image sizes are explicitly included in the regex so if your application uses another sizes, you need to update the regex to match your application settings
        - you might need to [create your own](https://github.com/shopsys/deployment#customize-deployment) storefront nginx config file for that purpose
