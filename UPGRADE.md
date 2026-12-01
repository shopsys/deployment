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

- removed `namespace.yaml` manifest from kustomize resources ([#79](https://github.com/shopsys/deployment/pull/79))
    - the `kubernetes/namespace.yaml` manifest was deleted, the namespace is now only created by `kubectl create namespace` at the beginning of the deploy and it is no longer a part of the applied configuration
    - **BC break**: if you have your own `kustomization.yaml` in `orchestration/kubernetes/kustomize/webserver/` or in any of `orchestration/kubernetes/kustomize/migrate-application/*/`, remove the `namespace.yaml` line from its resources, otherwise `kustomize build` fails on the missing file and the deploy ends with an error (in the worst case after the `cron` deployment was scaled to zero, so crons are not run until the next successful deploy)
        - in `kustomize/webserver/kustomization.yaml`:
            ```diff
                resources:
                    - ../../services/storefront.yaml
            -       - ../../namespace.yaml
                    - ../../configmap/nginx.yaml
            ```
        - in `kustomize/migrate-application/*/kustomization.yaml`:
            ```diff
                resources:
            -       - ../../../namespace.yaml
            ```
    - if you have your own `namespace.yaml` in `orchestration/kubernetes/`, it is no longer applied, you can remove it
        - labels and annotations of the namespace defined in this file (e.g. `pod-security.kubernetes.io/*` or labels used by selectors of network policies and monitoring) stay on the existing namespace, but their changes are no longer propagated and a newly created namespace does not have them at all
        - manage labels and annotations of the namespace outside of this package (e.g. by `kubectl label namespace` or by the tool you use to provision the cluster)
    - `namespace` was removed from the metadata of `horizontalPodAutoscaler.yaml` and `horizontalStorefrontAutoscaler.yaml`, it is set by `kustomize/webserver/kustomization.yaml` as for all other resources
- define autoscaling behavior with rolling update strategy ([#78](https://github.com/shopsys/deployment/pull/78))
    - **BC break**: horizontal pod autoscaling of `webserver-php-fpm` and `storefront` deployments is now enabled by default (`ENABLE_AUTOSCALING` was `false` when not set)
        - default values are `2` for `MIN_PHP_FPM_REPLICAS` and `MIN_STOREFRONT_REPLICAS` and `3` for `MAX_PHP_FPM_REPLICAS` and `MAX_STOREFRONT_REPLICAS`
        - when `RUNNING_PRODUCTION` is set to `0` or `DOWNSCALE_RESOURCE` is set to `1`, these variables are ignored and both deployments always run in exactly 2 replicas
        - projects that did not set `ENABLE_AUTOSCALING` ran a single pod of PHP-FPM and a single pod of storefront, after the upgrade they run at least 2 pods of each on all environments, so check the capacity of your clusters (especially of the devel one)
        - to keep the previous behavior, set `ENABLE_AUTOSCALING=false` in your `deploy-project.sh`
            - no autoscaler is deployed then, autoscalers existing in the namespace are deleted during the deploy and both deployments run in the number of replicas defined in their manifests
        - variable `ENABLE_AUTOSCALING` is no longer required by the deploy script, you can remove `ENABLE_AUTOSCALING=true` from your `deploy-project.sh`
    - autoscalers are now part of `kustomize/webserver`, so they are applied together with the deployments and they are no longer deleted before each deploy and created again after it
        - `horizontalPodAutoscaler.yaml` and `horizontalStorefrontAutoscaler.yaml` are added to resources of `kustomize/webserver/kustomization.yaml` by `deploy/parts/autoscaling.sh`, do not add them to your own `kustomization.yaml`
    - when autoscaling is enabled, `replicas` are removed from `webserver-php-fpm` and `storefront` deployments (including the ones overridden in your `orchestration/kubernetes/deployments/`), because the number of replicas is managed by the autoscalers and it must not be reset on every deploy
        - the first deploy after the upgrade of a project with autoscaling already enabled scales both deployments down to 1 replica for the last time (the same thing happened on every deploy until now), because removing `replicas` from the applied manifest resets it to the default value; the autoscalers scale the deployments back up right after that
        - to avoid it, either run the first deploy outside of peak hours, or remove `replicas` from the last applied configuration of both deployments before the first deploy (this step does not change the number of pods):
            ```sh
            kubectl apply edit-last-applied deployment/webserver-php-fpm --namespace=<your-namespace>
            kubectl apply edit-last-applied deployment/storefront --namespace=<your-namespace>
            ```
        - the same one-time scale down happens on the first deploy after you switch `ENABLE_AUTOSCALING` from `false` to `true`
        - see [Migrating Deployments and StatefulSets to horizontal autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/#migrating-deployments-and-statefulsets-to-horizontal-autoscaling) for more information
    - autoscalers have a new `behavior` section
        - scale up is not delayed (stabilization window is 0 seconds) and it adds at most 2 pods or 50 % of pods (whichever is higher) per minute
        - scale down uses a stabilization window of 600 seconds and it removes at most 1 pod or 30 % of pods (whichever is higher) per minute
    - `storefront` deployment has now an explicit rolling update strategy and `maxSurge` of `webserver-php-fpm` deployment was changed from `1` to `50%`
        - with autoscaling enabled, the strategy of both deployments depends on the minimal number of replicas: `maxSurge: 50%` and `maxUnavailable: 0` for less than 4 replicas, `maxUnavailable: 25%` for 4 and more replicas and also `maxSurge: 25%` for 6 and more replicas
    - if you have your own `horizontalPodAutoscaler.yaml`, `horizontalStorefrontAutoscaler.yaml`, `webserver-php-fpm.yaml` or `storefront.yaml` in `orchestration/kubernetes/`, apply these changes manually
- removed GCloud-specific docker registry secret creation ([#77](https://github.com/shopsys/deployment/pull/77))
    - **BC break**: variables `GCLOUD_DEPLOY`, `GCLOUD_CONTAINER_REGISTRY_EMAIL` and `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` are no longer supported
        - the `dockerregistry` secret is now always created from `CI_REGISTRY`, `DEPLOY_REGISTER_USER` and `DEPLOY_REGISTER_PASSWORD` variables, the secret for `eu.gcr.io` is no longer created
        - deploy script fails right at the beginning when `GCLOUD_DEPLOY` is set to `true`, remove all three variables from your project
    - if your project pulls images from Google Container Registry or Artifact Registry, set these variables instead:
        - `CI_REGISTRY` to the host of your registry (e.g. `eu.gcr.io` or `europe-west3-docker.pkg.dev`)
            - `CI_REGISTRY` is predefined by GitLab CI, so set it only for the deploy job if other jobs of your pipeline use the GitLab registry
        - `DEPLOY_REGISTER_USER` to `_json_key_base64`
        - `DEPLOY_REGISTER_PASSWORD` to the base64-encoded content of the service account key file on a single line (e.g. `base64 -w 0 key.json`)
            - do not use the `_json_key` user with the plain JSON key, the value is not quoted in the deploy script and a value with spaces or quotes breaks the creation of the secret
    - `CI_REGISTRY` variable is now required, deploy script fails right at the beginning when it is not set
        - the variable is set automatically in GitLab CI when the container registry of the project is enabled, set it manually if you run the deploy from elsewhere
- added startup probe and changed timing of liveness and readiness probes of the `storefront` deployment ([#76](https://github.com/shopsys/deployment/pull/76))
    - the `storefront` container has a new startup probe (`/api/health`, every 2 seconds, timeout 2 seconds, 60 attempts), so the storefront has up to 120 seconds to start before the container is restarted (it was about 45 seconds before)
        - liveness and readiness probes are not run until the startup probe succeeds, so `initialDelaySeconds` was removed from both of them
    - liveness probe is now run every 10 seconds (it was every 5 seconds), timeout stays 5 seconds and the container is restarted after 3 failed attempts in a row
    - readiness probe is now run every 3 seconds (it was every 5 seconds) with timeout 3 seconds (it was 5 seconds), the pod stops receiving traffic after 3 failed attempts in a row
    - the first deploy after the upgrade restarts the storefront pods by a rolling update, because the pod template was changed
    - if you have your own `storefront.yaml` in `orchestration/kubernetes/deployments/`, apply the changes of probes manually, otherwise the storefront runs with the previous probes as before
- added probes and memory resources for RabbitMQ ([#75](https://github.com/shopsys/deployment/pull/75))
    - the `rabbitmq` container has new startup, liveness and readiness probes, so the `rabbitmq` service points to the pod only after RabbitMQ is fully booted
        - the probes run `rabbitmq-diagnostics` as the `rabbitmq` user (`su-exec rabbitmq rabbitmq-diagnostics ...`), so the Erlang cookie in the data volume is never created by `root`
    - the `rabbitmq` container has now memory request `256Mi` and memory limit `512Mi` (there was no memory request or limit before), the request is the same on all environments
        - RabbitMQ does not detect the memory limit of the container, so the memory high watermark is set to `300MiB` in the new `rabbitmq` configmap (`kubernetes/configmap/rabbitmq.yaml`) that is mounted as `/etc/rabbitmq/conf.d/20-memory.conf`; publishers are blocked when RabbitMQ uses more memory, instead of the container being killed
        - if your project needs more memory for RabbitMQ, override `rabbitmq.yaml` in both `orchestration/kubernetes/deployments/` and `orchestration/kubernetes/configmap/` and raise the memory limit together with the watermark (keep a reserve of about 200 MB for the probes)
    - the `rabbitmq` pod has `terminationGracePeriodSeconds` set to `90`
    - fixed ports of the `rabbitmq` container, port `5672` is now named `rabbitmq` and port `15672` is named `rabbitmq-management` (port `5672` was not listed before)
    - the first deploy after the upgrade restarts the RabbitMQ pod once, because the pod template was changed
    - if you have your own `rabbitmq.yaml` in `orchestration/kubernetes/deployments/`, apply these changes manually, otherwise RabbitMQ runs without probes and memory limit as before
        - if you add the memory limit, mount also the `rabbitmq` configmap with the watermark
            ```diff
                spec:
            +       volumes:
            +           -   name: config
            +               configMap:
            +                   name: rabbitmq
                    containers:
                        -   name: rabbitmq
                            # ...
                            volumeMounts:
                                -   name: rabbitmq-data
                                    mountPath: /var/lib/rabbitmq
            +                   -   name: config
            +                       mountPath: /etc/rabbitmq/conf.d/20-memory.conf
            +                       subPath: memory.conf
            ```
    - if you have your own `kustomization.yaml` of `migrate-application` in `orchestration/kubernetes/kustomize/`, add `../../../configmap/rabbitmq.yaml` to its resources, otherwise the `rabbitmq` pod does not start because of the missing configmap
- changed container order for Redis ([#74](https://github.com/shopsys/deployment/pull/74))
    - the `redis` container is now the first container of the `redis` deployment and the `redis-exporter` container is the second one, so `kubectl logs` and `kubectl exec` target Redis by default
    - the first deploy after the upgrade restarts the Redis pod once, because the pod template was changed
        - Redis runs without persistence, so the new pod starts empty and everything stored in Redis is lost, plan the first deploy accordingly
    - resource requests of Redis on non-production environments (`RUNNING_PRODUCTION=0` or `DOWNSCALE_RESOURCE=1`) are now set to the container named `redis` instead of the container on a fixed position
    - if you have your own `redis.yaml` in `orchestration/kubernetes/deployments/`, you do not have to change the order of the containers, but the Redis container has to be named `redis`, otherwise its resource requests are not lowered
        - if you keep the previous order, the Redis pod is not restarted by this change
- cache warmup is now run as an init container instead of a `postStart` lifecycle hook ([#73](https://github.com/shopsys/deployment/pull/73))
    - `phing warmup` is run by the new `warmup` init container of the `webserver-php-fpm` deployment, so PHP-FPM is started with already warmed up cache and the output of the warmup is available in the logs of the init container (`kubectl logs <pod> -c warmup`)
    - environment variables from `ENVIRONMENT_VARIABLES` are set also to the init container named `warmup`
    - if you have your own `webserver-php-fpm.yaml` in `orchestration/kubernetes/deployments/`, apply these changes manually, otherwise the cache is not warmed up before PHP-FPM is started (or it is warmed up by the `postStart` hook as before, if you keep it):
        - add the `warmup` init container after the `copy-source-codes-to-volume` init container, the name of the container has to be `warmup`, otherwise it does not get the environment variables
            ```diff
                initContainers:
                    -   name: copy-source-codes-to-volume
                        # ...
            +       -   name: warmup
            +           image: "{{TAG}}"
            +           workingDir: /var/www/html
            +           command: ["/var/www/html/phing", "-S", "warmup"]
            +           volumeMounts:
            +               -   name: source-codes
            +                   mountPath: /var/www/html
            +               -   name: domains-urls
            +                   mountPath: /var/www/html/{{DOMAINS_URLS_FILEPATH}}
            +                   subPath: "{{DOMAINS_URLS_FILENAME}}"
            +               -   name: fe-api-keys-volume
            +                   readOnly: true
            +                   mountPath: /var/www/html/config/frontend-api
            ```
        - remove the `postStart` hook from the `php-fpm` container
            ```diff
                lifecycle:
            -       postStart:
            -           exec:
            -               command: ["/var/www/html/phing", "-S", "warmup"]
                    preStop:
            ```
- cron pod is now always deleted gracefully ([#72](https://github.com/shopsys/deployment/pull/72))
    - locking of crons and waiting for running cron instances was moved from the deploy script to the `preStop` hook of the `cron` pod, so crons are finished gracefully also when the pod is evicted or the node is drained
    - the `cron` pod has `terminationGracePeriodSeconds` set to `3000`, so running cron instances have up to 50 minutes to finish, after that the pod is killed
    - deploy script scales the `cron` deployment to zero and waits until the `cron` pod is deleted before the application is migrated
    - the `cron` deployment and its `cron-env` and `cron-list` configmaps are now deployed together with the webserver from `kustomize/webserver`, the `kustomize/cron` kustomization was removed
    - **BC break**: your project has to contain the `deploy:cron:lock` and `deploy:cron:watch` console commands (`./bin/console deploy:cron:lock`), because the `preStop` hook calls them instead of the `cron-lock` and `cron-watch` phing targets
        - without these commands the `preStop` hook does not wait for anything and running cron instances are killed immediately when the pod is deleted
    - **BC break**: run the first deploy after the upgrade when no long-running cron is in progress
        - the `cron` pod deployed by the previous version does not have the new `preStop` hook yet and the deploy script no longer locks and watches crons by itself, so cron instances running during this one deploy are killed after 30 seconds
    - if you have your own `kustomization.yaml` in `orchestration/kubernetes/kustomize/webserver/`, add the cron resources to it, otherwise the `cron` deployment stays scaled to zero after the deploy and no crons are run:
        ```diff
            resources:
                - ../../deployments/webserver-php-fpm.yaml
                - ../../services/webserver-php-fpm.yaml
                - ../../deployments/storefront.yaml
        +       - ../../deployments/cron.yaml
                - ../../services/storefront.yaml
                - ../../configmap/nginx.yaml
                - ../../configmap/production-php-fpm.yaml
                - ../../configmap/production-php-opcache.yaml
        +       - ../../configmap/cron-env.yaml
        +       - ../../configmap/cron-list.yaml
                - ../../ingress/ingress-rabbitmq.yaml
        ```
    - if you have your own `kustomization.yaml` in `orchestration/kubernetes/kustomize/cron/`, delete it, it is no longer used
        - move your changes of this file (e.g. additional resources or patches) to `orchestration/kubernetes/kustomize/webserver/kustomization.yaml`
    - if you have your own `cron.yaml` in `orchestration/kubernetes/deployments/`, apply these changes manually, otherwise running cron instances are killed after 30 seconds on every deploy:
        - set `strategy.type` to `Recreate`, so the new `cron` pod is not started until the previous one is terminated
        - set `terminationGracePeriodSeconds` to `3000` and `progressDeadlineSeconds` to `3600` (it has to be higher than the grace period)
        - replace the `preStop` hook (`sleep 5`) with the new one that calls `deploy:cron:lock` and `deploy:cron:watch`
        - take over the new `command` and `args` of the container, the shell has to stay as PID 1, run the cron daemon on background and stop it on `SIGTERM` and `SIGQUIT`
            - cron daemon running as PID 1 ignores these signals, so the pod would be terminating for the whole grace period and no crons would be run in the meantime
- fixed liveness and readiness probes of the `webserver-php-fpm` deployment ([#71](https://github.com/shopsys/deployment/pull/71))
    - readiness probe of the `webserver` container (`/health`) now uses PHP-FPM `ping` endpoint instead of nginx `stub_status`, so the pod receives traffic only when PHP-FPM is able to respond
    - liveness probe of the `webserver` container is now a TCP check of the nginx health port (`80`), so it does not depend on PHP-FPM and does not require any location in the nginx configuration
    - `php-fpm` container has a new liveness probe that checks PHP-FPM is listening on `127.0.0.1:9000`
    - **BC break**: update the `/health` location of the health check server block in `project-nginx.conf` in your project's `app/orchestration/kubernetes/configmap/nginx.yaml` file before deploying
        - without this change the deployment still works, but the readiness probe keeps passing on nginx `stub_status` and does not reflect the state of PHP-FPM
        - the health check server block has to keep listening on all addresses (`listen 80;`), because the probes connect to the pod IP
        ```diff
            server {
                listen 80;
                root /var/www/html/web;

                location /health {
        -           stub_status  on;
                    access_log   off;
        +
        +           include fastcgi_params;
        +           fastcgi_read_timeout 3s;
        +           fastcgi_param SCRIPT_FILENAME /ping;
        +           fastcgi_param SCRIPT_NAME     /ping;
        +           fastcgi_param REQUEST_METHOD  GET;
        +
        +           fastcgi_pass php-upstream;
                }
            }
        ```
    - if you have your own `production-php-fpm.yaml` in `orchestration/kubernetes/configmap/`, enable the ping endpoint in the `[www]` pool, otherwise the readiness probe using the updated `/health` location fails, new pods never become ready and the deployment fails:
        ```diff
            [www]

            listen = 127.0.0.1:9000
        +   ping.path = /ping
        +   ping.response = pong
        ```
    - if you have your own `webserver-php-fpm.yaml` in `orchestration/kubernetes/deployments/`, apply the changes of probes, `health` port name and `preStop` hook of the `php-fpm` container manually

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
