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
| USING_CLOUDFLARE             | _1_ OR _0_                       | Set to 1 if your site is using Cloudflare (enables IP whitelisting)                                                         | production/devel |
| MCP_INGRESS_ENABLED          | _1_ OR _0_                       | Set to 0 to disable the separate ingress publishing the MCP endpoints without HTTP basic auth (default: 1)                  | production/devel |
| MCP_IP_WHITELIST             | 203.0.113.0/24, 198.51.100.10/32 | VPN egress IP ranges allowed to access MCP; when empty, MCP access is not restricted by source IP                           | production/devel |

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

### Enable TTFB monitoring (Prometheus Probe)

Time to first byte of selected pages can be measured by [Prometheus Operator](https://prometheus-operator.dev/) `Probe` objects generated by the deployment.

The cluster has to meet these prerequisites (the values are fixed in `kubernetes/manifest-templates/probe.template.yaml`, override the template in `orchestration/kubernetes/manifest-templates/` if your cluster differs):

- Prometheus Operator with the `Probe` CRD (`monitoring.coreos.com/v1`) supporting the `spec.scrapeClass` field (Prometheus Operator v0.72.0 or newer), and Prometheus configured to select `Probe` objects from the project namespace
- blackbox exporter reachable at `prometheus-blackbox-exporter.monitoring.svc.cluster.local:9115`
- module `http_ttfb` defined in the blackbox exporter configuration
- scrape class `ttfb` defined in the `Prometheus` resource
- the account used for the deployment allowed to create, update, list and delete `probes.monitoring.coreos.com` in the project namespace

Without the `Probe` CRD the deployment fails in the "Deploy Webserver and PHP-FPM container" step.
Without the module or the scrape class the deployment succeeds, but nothing is measured.

Add `source "${DEPLOY_TARGET_PATH}/parts/probes.sh"` to `deploy-project.sh` right before the `source` of `deploy.sh` and add a `TTFB_PROBES` associative array — key is the probe
type, value is the URL path (empty for root):

```diff
+ declare -A TTFB_PROBES=(
+     ["Homepage"]="/"
+     ["Detail"]="/some/product-path"
+     ["Pre-list"]="/some/category-path"
+ )
+ TTFB_PROBES_DOMAIN=DOMAIN_HOSTNAME_1   # optional; default DOMAIN_HOSTNAME_1
```

The probe type may contain only letters and digits, optionally separated by single hyphens (e.g. `Homepage`, `Pre-list`), and may be at most 58 characters long.
A probe with an invalid type is skipped with a warning.
Types must be unique regardless of letter case (`Detail` and `detail` would both create `ttfb-detail`), otherwise the deployment fails while the manifests are being prepared.
The type is used as-is for the `type` label of the measured metrics, the `Probe` object is named `ttfb-<lowercased type>` (e.g. `ttfb-pre-list`).

Probes are generated only when the environment part of `PROJECT_NAME` (the second dash-separated part) is `prod`, e.g. `myproject-prod`.
The value of `RUNNING_PRODUCTION` does not affect whether the probes are generated, it only affects HTTP auth.
In other environments, or when `TTFB_PROBES` is empty or not declared, no probes are generated.

If the domain is behind HTTP auth (`RUNNING_PRODUCTION` is not `1` or the domain is listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`), `HTTP_AUTH_CREDENTIALS` (in the `username:password` format) is automatically URL-encoded and embedded into the probe URL.
Be aware that the credentials are then stored in plain text in the `Probe` object and in the generated Prometheus configuration (and they are printed to the job log with `DISPLAY_FINAL_CONFIGURATION=1`), so anyone who can read `Probe` objects in the namespace or access the Prometheus UI can see them.
When HTTP auth is active and `HTTP_AUTH_CREDENTIALS` is not set, no probes are generated and a warning is printed (the same applies when the variable named in `TTFB_PROBES_DOMAIN` is not set).

Generated `Probe` objects are labeled with `app.kubernetes.io/managed-by: shopsys-deployment`, `app.kubernetes.io/component: ttfb-probe` and `app.kubernetes.io/name: ttfb-<lowercased type>`.
Every deployment deletes the probes with these labels that are no longer configured, so a removed or renamed probe type (or removing `TTFB_PROBES` completely) is cleaned up from the cluster automatically.
`Probe` objects without these labels (e.g. created manually) are never deleted.
When any configured probe is skipped with a warning (invalid type, domain variable not set, missing `HTTP_AUTH_CREDENTIALS` or missing probe template), nothing is deleted in that deployment, so a configuration mistake does not remove probes that are already deployed.
An already existing probe with the same name is taken over by the deployment and gets the labels.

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

If your site is using Cloudflare, you can restrict direct access and allow traffic only through Cloudflare:

1. Enable Cloudflare protection by setting the environment variable `USING_CLOUDFLARE=1`.
2. By default, ALL domains will be protected. If you need to exclude specific domains from Cloudflare protection (e.g., for direct access or testing), add them to the `CLOUDFLARE_EXCLUDED_DOMAINS` array:
   ```diff
   ...
   +   CLOUDFLARE_EXCLUDED_DOMAINS=(
   +       DOMAIN_HOSTNAME_2  # This domain will not have Cloudflare IP restrictions
   +   )
   ...
   ```

This prevents users from bypassing Cloudflare by accessing your origin server directly.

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
