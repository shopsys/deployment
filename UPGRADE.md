# Upgrade notes

## How to Upgrade

1. In `composer.json` upgrade `shopsys/deployment` to new version:
    ```diff
   - "shopsys/deployment": "~2.1.3",
   + "shopsys/deployment": "~3.0.0",
    ```
2. Run `composer update shopsys/deployment`
3. Check files in mentioned pull requests and if you have any of them extended in your project, apply changes manually

## Upgrade from v5.5.0 to v5.6.0

- a value of `ENVIRONMENT_VARIABLES` containing a single quote or a line break no longer breaks the environment of the cron jobs (the `cron-env` configmap)
- `STOREFRONT_ENVIRONMENT_VARIABLES` are checked for emptiness the same way as `ENVIRONMENT_VARIABLES`: a value consisting of spaces is set instead of being skipped as empty, and values with spaces or `*` no longer print shell errors
- `deploy/parts/environment-variables.sh` writes all the variables of a container by a single yq call (the functions in the "Environment variables" section of `deploy/functions.sh`), which makes the step several times faster; the generated manifests are the same
  - if your project uses its own copy of the part, it keeps working as before (without the two fixes above)
  - if your `deploy-project.sh` works with the variables of the part after it is loaded: `ITERATOR` still ends at the position of `INTERNAL_ENDPOINT` in the Storefront container, the loop variables `key` and `ENV_LINE` are no longer left set
- manifests of the package can now be patched by strategic merge patches placed into `orchestration/kubernetes/patches/<target>/` and additional manifests deployed from `orchestration/kubernetes/resources/<target>/`, without overriding the whole manifest or the `kustomization.yaml`, see [Patch a manifest or add a resource](./README.md#patch-a-manifest-or-add-a-resource)
  - consider replacing the manifests you override only to change a few fields by patches, so they get the later changes of the package
  - containers you add get the environment variables by the new `ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` and `STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS` arrays of `deploy-project.sh`, see [Environment variables of your containers](./README.md#environment-variables-of-your-containers). They are processed by `deploy/parts/environment-variables.sh` of the package - a copy of the part in your project does not know them and the deployment stops when they are set
  - the `patches/` and `resources/` directories of `orchestration/kubernetes/` are reserved for this now: if your project already keeps its own files there (e.g. referenced from an overridden `kustomization.yaml`), move them into the directory of their target and remove them from the `kustomization.yaml`, the deployment stops on a file it cannot assign to a target
- consumers are added to the `migrate-application` kustomizations regardless of their indentation, so an overridden kustomization may use any indentation now
- `deploy/parts/deploy.sh` checks the configuration before it deploys anything, see [Checks before the deployment](./README.md#checks-before-the-deployment): a kustomization that cannot be built or a placeholder left in an image stops the deployment right away instead of after the migrations, other placeholders left in the manifests are reported
  - a resource with a placeholder in its image that the deployment does not wait for (e.g. a `CronJob` of your project) used to be deployed broken, it stops the deployment now
  - if your project forks `deploy/parts/deploy.sh`, the fork does not check anything; the check is the `validate_configuration` function of `deploy/functions.sh`
- the RabbitMQ management `Ingress` is no longer applied without a hostname, i.e. when `deploy-project.sh` does not load `deploy/parts/domain-rabbitmq-management.sh` (or loads it after `deploy/parts/kubernetes-variables.sh`): it was a catch-all of the ingress class, see [Publish the RabbitMQ management](./README.md#publish-the-rabbitmq-management)
  - nothing changes for projects loading the part
  - the `rabbitmq-domain` ingress applied by an earlier deployment is not deleted, the deployment lists it with the command deleting it, see [Resources that are no longer deployed](./README.md#resources-that-are-no-longer-deployed)
  - an overridden webserver `kustomization.yaml` listing the ingress under another path than `../../ingress/ingress-rabbitmq.yaml` stops the deployment, load the part or remove the ingress from the kustomization
- the Storefront, RabbitMQ and Gotenberg can be switched off by `STOREFRONT_ENABLED=0`, `RABBITMQ_ENABLED=0` and `GOTENBERG_ENABLED=0`, see [Deploy without the Storefront, RabbitMQ or Gotenberg](./README.md#deploy-without-the-storefront-rabbitmq-or-gotenberg)
  - nothing changes for projects that do not set them, all the components are deployed as before
  - if your project forks or patches `deploy/parts/deploy.sh`, or overrides a kustomization, only to deploy without a component, drop the fork, the patch or the override and set the switch instead; check your `nginx.yaml`, `VARS` and `ENVIRONMENT_VARIABLES` as the README describes
  - `USING_STOREFRONT` of the former deployment is not used, the deployment warns when it is set
  - the resources of a component switched off on an existing environment are not deleted, the deployment lists them with the command deleting them
  - a patch in `orchestration/kubernetes/patches/` of a resource of a switched off component is not applied, a file patching such a resource together with others stops the deployment
  - the switches are read when the project is deployed: `deploy-project.sh` may set them before or after it loads `deploy/functions.sh`, and they can be CI/CD variables of an environment
- an application keeping its configuration in another directory than `config/` (e.g. `app/config/`) sets it by `CONFIG_DIRECTORY`, the deployment generates `domains_urls.yaml` there and mounts it to the same path; nothing changes for projects that do not set it. A missing `domains_urls.yaml.dist` is reported by a clear error now
- the commands run after the rollout (`maintenance-off`, `clean-redis-old`, ...) and the locking of the crons run in a pod that is ready and not being deleted (`ready_pod_name` of `deploy/functions.sh`): a pod of the previous version, still running during its termination grace period, could be chosen and the command was killed with it (exit code 137)
  - if your project replaces the selection of the pod in `deploy/parts/deploy.sh` (e.g. by `sed`), check that it still applies, it is probably not needed anymore
- the check of the websites at the end of the deployment signs in by `HTTP_AUTH_CREDENTIALS` to the domains listed in `FORCE_HTTP_AUTH_IN_PRODUCTION` in production; they were checked without the credentials and skipped (401). A domain that does not respond with 200 now fails the deployment, as the other domains do; with wrong credentials it is still skipped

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
