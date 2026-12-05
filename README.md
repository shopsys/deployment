# Kubernetes Deployment

## How to install

1. Install package `composer require shopsys/deployment`

2. Copy [deploy-project.sh](https://github.com/shopsys/project-base/blob/HEAD/app/deploy/deploy-project.sh) into your project to `app/deploy/deploy-project.sh` 

3. Create or [copy](https://github.com/shopsys/project-base/blob/HEAD/app/deploy/basicHttpAuth) htpasswd file with login credentials to `app/deploy/basicHttpAuth` 
    > Default login for basicHttpAuth is `username/password`
      For info about how change http auth credentials see [Change HTTP auth](#change-http-auth) 

4. Copy [nginx.yaml](https://github.com/shopsys/project-base/blob/HEAD/app/orchestration/kubernetes/configmap/nginx.yaml) into your project to `app/orchestration/kubernetes/configmap/nginx.yaml`
5. Update your `gitlab-ci.yml`
    - create new stage with name deploy:
        ```diff
        stages:
            - build
            - test
            - review
        +   - deploy
            - service
        ```
    - Add new deploy template:

        ```yaml
        .deploy: &deploy
            image:
                name: shopsys/kubernetes-buildpack:2.0
            stage: deploy
            tags:
                - docker
            rules:
                -   if: '$CI_PIPELINE_SOURCE == "schedule"'
                    when: never
            script:
                - docker create -ti --name image ${TAG} bash
                - docker cp image:/var/www/html/var/ ./
                - mkdir -p /root/.kube/ && echo "${KUBE_CONFIG}" > /root/.kube/config
                - chmod +x ./deploy/deploy-project.sh && ./deploy/deploy-project.sh deploy
        ```
    - Add new jobs for deploy devel and production:

        ```yaml
        deploy:production:
            <<: *deploy
            resource_group: deploy_production
            variables:
                KUBE_CONFIG: ${KUBE_CONFIG_PROD}
            needs:
                - build
            rules:
                -   if: '$CI_PIPELINE_SOURCE == "schedule"'
                    when: never
                -   if: '$CI_COMMIT_BRANCH == "master" || $CI_COMMIT_BRANCH =~ /^master-.*$/'
                    when: manual
                    allow_failure: false
            environment:
                name: production
                url: https://${DOMAIN_HOSTNAME_1}
        
        deploy:devel:
            <<: *deploy
            resource_group: deploy_devel
            variables:
                KUBE_CONFIG: ${KUBE_CONFIG_DEVEL}
            needs:
                - build
                - test:standards
                - test:functional
                - test:acceptance
            rules:
                -   if: '$CI_PIPELINE_SOURCE == "schedule"'
                    when: never
                -   if: '$CI_COMMIT_BRANCH == "devel" || $CI_COMMIT_BRANCH =~ /^devel-.*$/'
            environment:
                name: devel
                url: https://${DOMAIN_HOSTNAME_1}
        ```

6. Set Environment variables to in Gitlab (Settings -> CI/CD -> Variables)

7. Push changes and have fun

## Environment Variables

Environment variables can be set in Gitlab (Settings -> CI/CD -> Variables)

If you want to define your custom variables see [Define custom variables](#define-custom-variables) section

| Name                         | Example                          | Description                                                                                                                 |            Scope |
|:-----------------------------|----------------------------------|-----------------------------------------------------------------------------------------------------------------------------|-----------------:|
| DEPLOY_REGISTER_USER         | deploy                           | Credentials for downloading docker images *1)                                                                               |              All |
| DEPLOY_REGISTER_PASSWORD     | *******                          | Credentials for downloading docker images *1)                                                                               |              All |
| DISPLAY_FINAL_CONFIGURATION  | _1_ OR _0_                       | Display configurations after kubernetes scripts are prepared                                                                |              All |
| RUNNING_PRODUCTION           | _1_ OR _0_                       | Enable/disable HTTP auth and mailer whitelist                                                                               | production/devel |
| FIRST_DEPLOY                 | _1_ OR _0_                       | Set to 1 if you are deploying project instance first time                                                                   | production/devel |
| DOMAIN_HOSTNAME_*            | example.com                      | Variable contains URL address for accessing website. See  [Add more or less domains](#add-more-or-less-domains)             | production/devel |
| ELASTICSEARCH_URL            | username:password@elasticsearch  | Elasticsearch login URL                                                                                                     |              All |
| POSTGRES_DATABASE_IP_ADDRESS | 127.0.0.1                        | Postgres host IP address                                                                                                    | production/devel |
| POSTGRES_DATABASE_PORT       | 5432                             | Postgres port                                                                                                               |              All |
| POSTGRES_DATABASE_PASSWORD   | *******                          | Postgres login password                                                                                                     | production/devel |
| PROJECT_NAME                 | project-prod                     | Name of project (Used for namespace, prefixes and S3 bucket) - must be distinct for production/devel with prod/devel suffix | production/devel |
| S3_API_HOST                  | https://s3.vshosting.cloud       | S3 API Host                                                                                                                 |              All |
| S3_API_USERNAME              | s3user                           | S3 API username                                                                                                             |              All |
| S3_API_PASSWORD              | *******                          | S3 API password                                                                                                             |              All |
| APP_SECRET                   | *******                          | Used to add more entropy to security related operations                                                                     |              All |
| RABBITMQ_DEFAULT_USER        | rabbitadmin                      | Default user used for RabbitMQ and the management service                                                                   |              All |
| RABBITMQ_DEFAULT_PASS        | *******                          | Password for the default RabbitMQ user                                                                                      |              All |
| RABBITMQ_IP_WHITELIST        | 123.456.123.422, 423.534.223.234 | IP Addresses (separated by comma) for which is the RabbitMQ Management accessible                                           |              All |
| USING_CLOUDFLARE             | _1_ OR _0_                       | Set to 1 if your site is using Cloudflare, see [Configure Cloudflare](#configure-cloudflare)                                | production/devel |
| CLOUDFLARE_IPS               | 103.21.244.0/22, 2400:cb00::/32  | IP ranges of the Cloudflare network (Gateway API only, default: downloaded from Cloudflare during the deployment)           | production/devel |
| MCP_INGRESS_ENABLED          | _1_ OR _0_                       | Set to 0 to disable the separate ingress / route publishing the MCP endpoints without HTTP basic auth (default: 1)          | production/devel |
| MCP_IP_WHITELIST             | 203.0.113.0/24, 198.51.100.10/32 | VPN egress IP ranges allowed to access MCP; when empty, MCP access is not restricted by source IP                           | production/devel |
| GATEWAY_API_ENABLED          | _1_ OR _0_                       | Set to 1 to publish the project via Gateway API instead of Ingress, see [Publish the project via Gateway API](#publish-the-project-via-gateway-api) | production/devel |
| GATEWAY_NAME                 | main                             | Name of the shared Gateway the project attaches to (default: main)                                                          | production/devel |
| GATEWAY_NAMESPACE            | nginx-gateway                    | Namespace of the shared Gateway (default: nginx-gateway)                                                                    | production/devel |
| GATEWAY_HTTP_LISTENER_NAME   | http                             | Name of the plain HTTP listener of the shared Gateway (default: http)                                                       | production/devel |

*1) Credentials can be generated in Gitlab (Settings -> Repository -> Deploy Tokens) with `read_registry` scope only 

You can add your custom variables. *Do not forget to edit your `deploy-project.sh` file*

## Customize deployment

You can override Kubernetes manifests by placing your custom manifests into `app/orchestration/kubernetes/` in your project.

*You need to mirror folders to be able to override manifests*

### Create new cron instance

1. Create new Phing target that will run your cron:
   ```xml
      <target name="cron-customers" description="....">
          <exec executable="${path.php.executable}" passthru="true" checkreturn="true">
              <arg value="${path.bin-console}" />
              <arg value="shopsys:cron" />
              <arg value="--instance-name=customers" />
          </exec>
      </target>
   ```
2. Declare new cron to your deploy configuration file (`deploy-project.sh`):
   
   As a key there is used phing target that you created in step 1. and value represents [crontab timer](https://crontab.guru/#*/5_*_*_*_*)
   ```diff
       ...
       declare -A CRON_INSTANCES=(
           ["cron"]='*/5 * * * *'
   +       ["cron-customers"]='*/5 * * * *'
       )
       ...
   ```

### Add more or less domains

> This example will work with 3 domains

1. Create environment variable for every domain:

    | Name                          | Value                              |
    |:------------------------------|------------------------------------|
    | DOMAIN_HOSTNAME_1             | mydomain.prod.shopsys.cloud        |
    | DOMAIN_HOSTNAME_2             | sk.mydomain.prod.shopsys.cloud     |
    | DOMAIN_HOSTNAME_3             | en.mydomain.prod.shopsys.cloud     |

2. Edit your `deploy-project.sh` file:
    ```diff
    ...
    function deploy() {
        DOMAINS=(
            DOMAIN_HOSTNAME_1
            DOMAIN_HOSTNAME_2
    +       DOMAIN_HOSTNAME_3
        )
    ...
    ```

### Define custom variables

1. Create Environment variable
2. Edit your `deploy-project.sh` file:
    ```diff
    ...
    declare -A ENVIRONMENT_VARIABLES=(
        ["DATABASE_HOST"]=${POSTGRES_DATABASE_IP_ADDRESS}
        ["DATABASE_NAME"]=${PROJECT_NAME}
        ["DATABASE_PORT"]=${POSTGRES_DATABASE_PORT}
    )
    ...
    ```
   Left part is name of variable in application and right part is name of variable Gitlab.

### Set custom Redis version 

Add new variable to `deploy-project.sh` and specify your redis version

```diff
  ...
  BASIC_AUTH_PATH="${BASE_PATH}/deploy/basicHttpAuth"
  DEPLOY_TARGET_PATH="${BASE_PATH}/var/deployment/deploy"
+ REDIS_VERSION='redis:4.0-alpine'

  function deploy() {
  ...
```

### Enable Horizontal pod autoscaling

Add new variables to `deploy-project.sh` to enable pod autoscaling:

- Enable this functionality:
  ```diff
  ...
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
          ...
      )
    
  +   ENABLE_AUTOSCALING=true
  ...
  ```
- If you need more replicas, then you can adjust those variables (default values are set to 2):
  - `MIN_PHP_FPM_REPLICAS`
  - `MAX_PHP_FPM_REPLICAS`
  - `MIN_STOREFRONT_REPLICAS`
  - `MAX_STOREFRONT_REPLICAS`

### How to launch only some domains
  Add to `deploy-project.sh` new array `FORCE_HTTP_AUTH_IN_PRODUCTION` with domains which should be not accessible without HTTP auth:
      
  ```diff
  ...
      )
  
  +   # This setting has no effect when `RUNNING_PRODUCTION` is set to `0`
  +   FORCE_HTTP_AUTH_IN_PRODUCTION=(
  +       DOMAIN_HOSTNAME_2
  +   )
  
      declare -A ENVIRONMENT_VARIABLES=(
  ...
  ```

### Change HTTP auth

1. Generate new HTTP auth string (for example [here](https://www.web2generators.com/apache-tools/htpasswd-generator)), or by command `htpasswd -nb username password`
2. Replace or add new HTTP auth string to `basicHttpAuth`
3. Set new credentials to variable in `deploy-project.sh`
  ```diff
  ...
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
          ...
      )
    
  +   HTTP_AUTH_CREDENTIALS="username:password"
  ...
  ```

### Whitelist IP addresses

There are two ways to set whitelisted IP addresses.

#### `WHITELIST_IPS` env variable on CI

You can set sensitive whitelisted IPs in your env variable like this:

```shell
WHITELIST_IPS="8.8.8.8, 217.23.44.23, 93.111.234.111"
```

#### `DEFAULT_WHITELIST_IPS` env variable in `deploy-project.sh`

For non-sensitive IPs, that you want to share between all environments you can use `DEFAULT_WHITELIST_IPS` in `deploy-project.sh` like this:

```shell
#                      Some IP   Another IP    Some service
DEFAULT_WHITELIST_IPS="8.8.8.8, 217.23.44.23, 93.111.234.111"
```

Values from both variables (`WHITELIST_IPS` and `DEFAULT_WHITELIST_IPS`) will be merged and used in the final configuration.

### Configure Cloudflare

If your site is using Cloudflare, set the environment variable `USING_CLOUDFLARE=1`. By default it applies to ALL domains. If some of them are not behind Cloudflare, add them to the `CLOUDFLARE_EXCLUDED_DOMAINS` array:

```diff
...
+   CLOUDFLARE_EXCLUDED_DOMAINS=(
+       DOMAIN_HOSTNAME_2  # This domain is not behind Cloudflare
+   )
...
```

The effect depends on how the project is published:

- with `Ingress`, the client IP address is read from the `CF-Connecting-IP` header, so the IP whitelists work with the addresses of the visitors. Direct access to the origin is **not** restricted
- with [Gateway API](#publish-the-project-via-gateway-api), the domains accept requests from the Cloudflare network only and the IP whitelists are not applied to them, see [Differences from the Ingress implementation](#differences-from-the-ingress-implementation)

### Publish the project via Gateway API

By default, the project is published by `Ingress` resources (ingress-nginx). With `GATEWAY_API_ENABLED=1` it is published via [Gateway API](https://gateway-api.sigs.k8s.io/) implemented by [NGINX Gateway Fabric](https://github.com/nginx/nginx-gateway-fabric) instead. Both ways can be used side by side in one cluster, so the projects can be switched one by one. `Ingress` support is going to be removed once all the projects are switched.

With Gateway API the project creates only resources in its own namespace (a `ListenerSet` with its HTTPS listeners, `Certificate`, `HTTPRoute` and NGINX Gateway Fabric policy resources) and attaches them to a shared `Gateway` managed by the cluster administrator.

#### Cluster requirements

- Gateway API CRDs v1.5 or newer (standard channel, `ListenerSet` is required) and NGINX Gateway Fabric 2.8 or newer (tested with 2.9) with snippets enabled (`--snippets`)
- a shared `Gateway` (by default `main` in the `nginx-gateway` namespace, see the `GATEWAY_*` variables) with
    - a plain HTTP listener on port 80 (by default named `http`) allowing routes from all namespaces
    - `spec.allowedListeners` allowing `ListenerSet` resources from the project namespaces - the HTTPS listeners and their certificates are owned by the projects
    - a `ClientSettingsPolicy` setting the maximum request body size. The deployment does not set any limit on its routes, so without it the NGINX default of 1 MB applies and bigger uploads are refused

    ```yaml
    apiVersion: gateway.networking.k8s.io/v1
    kind: Gateway
    metadata:
        name: main
        namespace: nginx-gateway
    spec:
        gatewayClassName: nginx
        allowedListeners:
            namespaces:
                from: All
        listeners:
            -   name: http
                port: 80
                protocol: HTTP
                allowedRoutes:
                    namespaces:
                        from: All
    ```
- [cert-manager](https://cert-manager.io/) with Gateway API support enabled and the `letsencrypt-prod` `ClusterIssuer` with two HTTP-01 solvers - the challenge has to be answered by the controller that receives the traffic of the domain. The `Certificate` resources of the projects published via Gateway API are labeled `acme-solver: gateway`:

    ```yaml
    solvers:
        -   http01:
                ingress:
                    class: nginx
        -   selector:
                matchLabels:
                    acme-solver: gateway
            http01:
                gatewayHTTPRoute:
                    parentRefs:
                        -   name: main
                            namespace: nginx-gateway
                            kind: Gateway
    ```
- the real client IP address (used by the IP allowlists) is resolved by the Gateway for all its hostnames at once (`NginxProxy` resource, `rewriteClientIP`). Behind a load balancer sending the PROXY protocol it has to be set to `ProxyProtocol` with the load balancer among the trusted addresses, otherwise the allowlists see the address of the load balancer

- the first HTTPS listener of any project adds the port 443 to the Service of the Gateway and restarts its NGINX pods (NGINX Gateway Fabric derives the ports from the listeners), and the port disappears again with the last one. Expect it when the first project is switched

Recommended settings of the shared Gateway (body size limit, timeouts, buffers) are in [docs/gateway/recommended-settings.yaml](./docs/gateway/recommended-settings.yaml).

#### Switch a project from Ingress to Gateway API

Before you start, check that

- the TLS secrets of the project are named `tls-<hostname>` and the `dnsNames` of its `Certificate` resources are the domain and its www/non-www counterpart (`kubectl get certificate -n <project-namespace> -o custom-columns=NAME:.metadata.name,SECRET:.spec.secretName,DNS:.spec.dnsNames`) - otherwise the certificates are issued again instead of being reused
- the DNS records of all the hostnames listed in `REDIRECT_DOMAINS` point to the cluster

1. Set `GATEWAY_API_ENABLED=1` and deploy the project. The Gateway API resources are created next to the existing `Ingress` resources, which are left untouched, so the project stays reachable through ingress-nginx
    - already issued certificates of the domains are reused: the `Certificate` resources have the same names, TLS secrets and `dnsNames` as the ones created for the ingresses. While an `Ingress` owns its `Certificate`, cert-manager removes the `acme-solver: gateway` label from it after every deployment, so a renewal still goes through ingress-nginx
    - certificates of new hostnames (the RabbitMQ management, whose secret is named `tls-<hostname>` instead of `tls-certificate`, and `REDIRECT_DOMAINS`) stay pending until the traffic is switched, as their challenges are answered through the Gateway. Pending challenges count against the limit of concurrent challenges of cert-manager shared by the whole cluster, so do not leave a project in this step for days
2. Check that the Gateway is ready to serve the project - the health check of the deployment still goes through ingress-nginx and says nothing about it:
    ```shell
    kubectl get certificate,httproute,listenerset --namespace <project-namespace>
    ```
    The certificates of the domains have to be `READY`, the `ListenerSet` and the routes accepted. Then switch the traffic to the Gateway on the load balancer in front of the cluster - for **all** the hostnames of the project (the domains, their www/non-www counterparts, the RabbitMQ management and `REDIRECT_DOMAINS`) and both the ports 80 and 443 - and check the project
3. Delete the `Ingress` resources and deploy the project again. Do not postpone it: until then a renewal of the certificates is attempted through ingress-nginx, which no longer receives the traffic. The deployment prints a warning while the ingresses exist
    ```shell
    kubectl delete ingress --all --namespace <project-namespace>
    ```
    The `Certificate` resources created for the ingresses are removed together with them and the deployment recreates them, now with the `acme-solver: gateway` label (the TLS secrets stay in place in the meantime). The command deletes every `Ingress` of the namespace, including those the project might have added on its own.

To switch back, switch the traffic back, unset `GATEWAY_API_ENABLED`, deploy the project and delete the resources created by the deployment. It includes the `Certificate` resources, which would otherwise keep renewing through the Gateway - cert-manager recreates them from the ingresses right away and reuses the TLS secrets:

```shell
kubectl delete httproutes.gateway.networking.k8s.io,listenersets.gateway.networking.k8s.io,certificates.cert-manager.io,accesspolicies.gateway.nginx.org,authenticationfilters.gateway.nginx.org,snippetsfilters.gateway.nginx.org \
    --selector app.kubernetes.io/managed-by=shopsys-deployment --namespace <project-namespace>
```

A brand-new project published via Gateway API from its first deployment cannot pass the health check of the deployment until the traffic of its domains goes to the Gateway - switch the traffic first, or set `DISABLE_WEBSITE_RUNNING_CHECK=true` for the first deployment.

#### Differences from the Ingress implementation

- overrides in `orchestration/kubernetes/ingress/` and `nginx.ingress.kubernetes.io/*` annotations have no effect, see [Customize the published routes](#customize-the-published-routes)
- the deployment validates the manifests against the cluster before the application is migrated (`kubectl apply --dry-run=server`), so a missing CRD or permission does not leave the application in the maintenance mode
- resources rendered by the deployment carry the `app.kubernetes.io/managed-by: shopsys-deployment` label and are deleted from the namespace when they are no longer rendered (a route of a removed domain, an IP allowlist that was turned off). With `Ingress`, such resources have to be deleted manually
- `WHITELIST_IPS`, `DEFAULT_WHITELIST_IPS`, `MCP_IP_WHITELIST`, `RABBITMQ_IP_WHITELIST` and `CLOUDFLARE_IPS` are validated and the deployment fails when they contain anything else than IP addresses or CIDR ranges (separated by commas or line breaks). An invalid address would be refused by NGINX and **block the configuration changes of all the projects on the shared Gateway**. The same applies to an invalid NGINX directive in a `SnippetsFilter` you add to the project
- `MCP_IP_WHITELIST`, `RABBITMQ_IP_WHITELIST` and `CLOUDFLARE_IPS` may contain 64 addresses at most and a project may publish 64 hostnames at most (the www/non-www counterparts count as well)
- domains behind Cloudflare (`USING_CLOUDFLARE`, see [Configure Cloudflare](#configure-cloudflare)) accept requests from the Cloudflare network only, they cannot be reached directly
    - the current [Cloudflare IP ranges](https://www.cloudflare.com/ips/) are downloaded during every deployment (the ranges bundled with the deployment are used with a warning when the download fails); set `CLOUDFLARE_IPS` to use your own list instead
    - the Gateway sees the Cloudflare addresses instead of the client ones there (NGINX Gateway Fabric cannot read the client IP from the `CF-Connecting-IP` header for selected domains), so `WHITELIST_IPS`, `DEFAULT_WHITELIST_IPS` and `MCP_IP_WHITELIST` are not applied to these domains (the deployment prints a warning) - restrict the access by a rule in Cloudflare instead; the HTTP basic auth stays required for everyone
    - the application still gets the client IP: the Gateway passes it in the `X-Forwarded-For` header (followed by the Cloudflare address) and the nginx of the application resolves it, as long as its `nginx.yaml` trusts the Cloudflare ranges (`set_real_ip_from`, part of the default `nginx.yaml` from project-base). The `X-Real-IP` header contains the Cloudflare address
    - HTTP-01 challenges of cert-manager are answered on the port 80 only. If Cloudflare redirects all the requests to HTTPS ("Always Use HTTPS") or connects to the origin over HTTPS only, the challenge may never reach the solver - exempt `/.well-known/acme-challenge/` from the redirect in Cloudflare, or use a DNS-01 solver for these domains
    - the RabbitMQ management hostname is not affected
- the `Strict-Transport-Security` header is no longer added by the ingress controller to every response. The application sends it on its own and the deployment adds it to the redirect from the www/non-www counterpart of a domain (`max-age=31536000; includeSubDomains`). The RabbitMQ management and the redirects of `REDIRECT_DOMAINS` do not send it and the `preload` directive formerly added by ingress-nginx (`hsts-preload`) is not sent

#### Redirect additional domains

Former or alternative domains of the e-shop can be redirected to a domain of the project. Add the `REDIRECT_DOMAINS` associative array (`declare -A`) to `deploy-project.sh`, keyed by the domain the hostnames are redirected to:

```diff
  ...
      DOMAINS=(
          DOMAIN_HOSTNAME_1
          DOMAIN_HOSTNAME_2
      )

+     declare -A REDIRECT_DOMAINS=(
+         [DOMAIN_HOSTNAME_1]="old-shop.com, www.old-shop.com"
+         [DOMAIN_HOSTNAME_2]="${REDIRECT_DOMAINS_SK}"
+     )
  ...
```

- every hostname has to be listed explicitly, including its `www` variant if it should be redirected too
- every hostname gets its own certificate, so its DNS record has to point to the cluster (and the load balancer has to send its traffic to the Gateway). Until then the certificate stays pending and the hostname is not served over HTTPS; the other hostnames are not affected
- the redirect keeps the path and the query string (`https://old-shop.com/some/page` is redirected to `https://<domain>/some/page`) and uses the `308` status code, plain HTTP is redirected to HTTPS on the requested hostname first. For a path-based domain (`example.com/en`) the hostname is redirected to `https://example.com/some/page`, the path of the domain is not added
- the redirected hostnames are not protected by HTTP basic auth and are not restricted to Cloudflare
- an empty value (e.g. a variable not set for the environment) is ignored, so the hostnames can be set per environment by CI/CD variables
- supported only with Gateway API, the deployment prints a warning otherwise

#### Customize the published routes

The manifests are rendered from the dot-prefixed templates in `kubernetes/gateway/` by replacing their `{{KEY}}` placeholders:

| Template                                    | Rendered resource                                                                                        |
|:--------------------------------------------|:---------------------------------------------------------------------------------------------------------|
| `.listener-set.yaml`, `.listener.yaml`      | `ListenerSet` named `eshop` with an HTTPS listener named `https-<hostname>` for every hostname           |
| `.certificate.yaml`                         | cert-manager `Certificate` for every hostname (together with its www/non-www counterpart)                |
| `.http-route.yaml`                          | application `HTTPRoute` of every domain (`eshop-domain-<index>`)                                         |
| `.http-route-redirect-https.yaml`           | `HTTPRoute` redirecting plain HTTP requests to HTTPS                                                     |
| `.http-route-redirect-hostname.yaml`        | `HTTPRoute` redirecting the www/non-www counterpart of a domain or a hostname from `REDIRECT_DOMAINS`    |
| `.http-route-mcp.yaml`                      | `HTTPRoute` publishing the MCP endpoints without HTTP basic auth (`eshop-mcp`)                           |
| `.http-route-rabbitmq.yaml`                 | `HTTPRoute` publishing the RabbitMQ management (`rabbitmq-domain`)                                       |
| `.authentication-filter.yaml`               | HTTP basic auth (`AuthenticationFilter` named `http-auth`), only if a domain is protected by it          |
| `.snippets-filter-http-auth-whitelist.yaml` | `SnippetsFilter` letting the whitelisted IPs bypass the HTTP basic auth (`http-auth-whitelist`)          |
| `.snippets-filter-hsts.yaml`                | `SnippetsFilter` adding the HSTS header to the www/non-www redirect (`hsts`)                             |
| `.access-policy.yaml`                       | IP allowlist (`AccessPolicy`) of the MCP route, the RabbitMQ management and the routes behind Cloudflare |

The names `eshop`, `http-auth`, `http-auth-whitelist` and `hsts` are referenced by the deployment and by the other templates, do not rename them. The names of the routes are passed to the templates in the `{{ROUTE_NAME}}` placeholder.

##### Change a published route

Copy the template into `app/orchestration/kubernetes/gateway/` in your project and edit it, e.g. add a filter to `.http-route.yaml` (the HTTP basic auth filters are appended to yours).

##### Add a route or a filter

Any manifest without the leading dot placed into `app/orchestration/kubernetes/gateway/` is deployed as it is when the project is published via Gateway API. Besides the placeholders available in every manifest (`{{PROJECT_NAME}}`, ...) you can use `{{GATEWAY_NAME}}`, `{{GATEWAY_NAMESPACE}}`, `{{GATEWAY_HTTP_LISTENER_NAME}}` and `{{DOMAIN_HOSTNAME_<n>}}` standing for the hostname of a domain (without the path of a path-based domain):

```yaml
# app/orchestration/kubernetes/gateway/http-route-feeds.yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
    name: feeds
spec:
    parentRefs:
        -   group: gateway.networking.k8s.io
            kind: ListenerSet
            name: eshop
            sectionName: "https-{{DOMAIN_HOSTNAME_1}}"
    hostnames:
        - "{{DOMAIN_HOSTNAME_1}}"
    rules:
        -   matches:
                -   path:
                        type: PathPrefix
                        value: /feeds
            backendRefs:
                -   name: webserver-php-fpm
                    port: 8080
```

> [!WARNING]
> Nothing is inherited by your routes from the application route:
> - HTTP basic auth: a route is publicly reachable even outside production, unless its rules reference the `http-auth` `AuthenticationFilter` (and the `http-auth-whitelist` `SnippetsFilter` if you use the IP whitelist). These filters exist only in the environments where a domain is protected by HTTP basic auth, a route referencing them does not work elsewhere
> - the restriction to the Cloudflare network

##### Change the body size limit or timeouts of a route

The maximum request body size and the timeouts are set on the Gateway for all the projects (see [Cluster requirements](#cluster-requirements)). To change them for a route of your project, add a policy targeting the route - it overrides the settings of the Gateway. Keep in mind that the nginx of the application has its own limits (`client_max_body_size` and `fastcgi_read_timeout` in `nginx.yaml`):

```yaml
# app/orchestration/kubernetes/gateway/client-settings-policy-eshop-domain-0.yaml
apiVersion: gateway.nginx.org/v1alpha1
kind: ClientSettingsPolicy
metadata:
    name: eshop-domain-0
spec:
    targetRef:
        group: gateway.networking.k8s.io
        kind: HTTPRoute
        name: eshop-domain-0
    body:
        maxSize: 64m
```

Use a `ProxySettingsPolicy` the same way for the timeouts (`spec.timeout.read`, `spec.timeout.send`).

##### Publish another hostname

A new hostname needs a certificate, HTTPS listener and redirects. Call `gateway_publish_hostname` in your `deploy-project.sh` after `domains.sh` is loaded and render your route from a template (a dot-prefixed file in `app/orchestration/kubernetes/gateway/` naming the route `"{{ROUTE_NAME}}"`):

```diff
  source "${DEPLOY_TARGET_PATH}/parts/domains.sh"
+ gateway_publish_hostname "static.example.com"
+ # gateway_render_route <template> <route-name> <allowed-ips> [PLACEHOLDER=value ...]
+ gateway_render_route ".http-route-static.yaml" "static" "" "HOSTNAME=static.example.com"
```

`gateway_render_route` renders the route and, if the third argument is not empty, an IP allowlist restricting the access to it. The `gateway_*` functions do nothing when the project is published by `Ingress`, so the same `deploy-project.sh` works in both modes.

### Notify about deployment on Slack

You can enable automatic notification of your deployment directly into Slack channel. It has some features:

1. Notify about starting of deployment with a preview of features

![Notify about starting of deployment with preview of features](./docs/images/slack-deploy-start.png)

> [!TIP]
> If you are using Jira and you use `[ABC-123]` in the commit message, it will automatically create a link to the URL that is specified by `JIRA_URL` environment variable

> [!TIP]
> Script will exclude commits that contain `!ignore` keyword

2. Notify about the end of deployment. There are two possible alerts - Success and Error

![Notify about end of deployment](./docs/images/slack-deploy-end.png)

This script works only with Gitlab and Slack, but you can override `deploy/slack-notification.py` if you want to change behavior. For Slack, you have to create some Slack App with permissions (`chat:write`, `chat:write.public`).

There has to be set some environment variables list in the table bellow:

| ENVIRONMENT VARIABLE  | Additional information |
| -------------         | -------------          |
| `CI_API_V4_URL` | Automatic by Gitlab    |
| `CI_PROJECT_ID` | Automatic by Gitlab    |
| `CI_JOB_URL` | Automatic by Gitlab    |
| `CI_COMMIT_SHA` | Automatic by Gitlab    |
| `API_TOKEN` | Token for Gitlab API that has access to read deployments    |
| `JIRA_URL` | Set URL for link Jira ID to Jira.   |
| `SLACK_TOKEN` | Slack Bot User OAuth Token    |
| `SLACK_CHANNEL` | Channel ID to post messages into. This variable should be set only for production Environment   |
| `SLACK_DISABLE_CHANGES` | If set to `true`, no message with changes will be posted   |

### Run background jobs only on selected nodes

Backend pods such as RabbitMQ, Cron and Consumers can be run only on selected nodes. Those pods have already configured tolerations, so you can use taints to select nodes where those pods will be run.

Add taint to nodes where you want to run those pods
   ```shell
   kubectl label nodes <node-name> workload=background
   kubectl taint nodes <node-name> workload=background:NoSchedule
   ```

Other pods will run on other nodes without this taint.
