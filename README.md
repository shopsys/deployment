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
| RABBITMQ_DOMAIN_HOSTNAME     | rabbitmq.example.com             | Hostname of the RabbitMQ Management, see [Publish the RabbitMQ management](#publish-the-rabbitmq-management) (default: rabbitmq.<first domain>) | production/devel |
| USING_CLOUDFLARE             | _1_ OR _0_                       | Set to 1 if your site is using Cloudflare (requests bypassing Cloudflare are refused)                                       | production/devel |
| MCP_INGRESS_ENABLED          | _1_ OR _0_                       | Set to 0 to disable the separate ingress publishing the MCP endpoints without HTTP basic auth (default: 1)                  | production/devel |
| MCP_IP_WHITELIST             | 203.0.113.0/24, 198.51.100.10/32 | VPN egress IP ranges allowed to access MCP; when empty, MCP access is not restricted by source IP                           | production/devel |
| ENABLE_CONSUMER_AUTOSCALING  | _true_ OR _false_                | Enable autoscaling of the consumers declared in `deploy/consumers.yaml` by RabbitMQ queue backlog (default: false; when the file is present, any value other than `true` or `false` fails the deploy), see [Consumers](#consumers) | production/devel |
| STOREFRONT_ENABLED           | _1_ OR _0_                       | Set to 0 when the project has no Storefront, see [Deploy without the Storefront, RabbitMQ or Gotenberg](#deploy-without-the-storefront-rabbitmq-or-gotenberg) (default: 1) | All |
| RABBITMQ_ENABLED             | _1_ OR _0_                       | Set to 0 when the project does not use RabbitMQ, see [Deploy without the Storefront, RabbitMQ or Gotenberg](#deploy-without-the-storefront-rabbitmq-or-gotenberg) (default: 1) | All |
| GOTENBERG_ENABLED            | _1_ OR _0_                       | Set to 0 when the project does not use Gotenberg, see [Deploy without the Storefront, RabbitMQ or Gotenberg](#deploy-without-the-storefront-rabbitmq-or-gotenberg) (default: 1) | All |
| TTFB_PROBES_ENABLED          | _1_ OR _0_                       | Set to 0 to switch the TTFB probes off, see [Enable TTFB monitoring](#enable-ttfb-monitoring-prometheus-probe) (default: 1) | All |
| CONFIG_DIRECTORY             | app/config                       | Directory of the configuration of the application relative to it, where `domains_urls.yaml.dist` (or `.yml.dist`) is; the generated `domains_urls.yaml` is mounted to the same path in the containers (default: config) | All |

*1) Credentials can be generated in Gitlab (Settings -> Repository -> Deploy Tokens) with `read_registry` scope only 

You can add your custom variables. *Do not forget to edit your `deploy-project.sh` file*

## Checks before the deployment

Cron and the webserver are deployed only after the application is migrated, while the maintenance page is turned on. So that a configuration that cannot be deployed does not leave the site in maintenance, `deploy/parts/deploy.sh` checks what it is going to deploy before it does anything (before the crons are locked and the application is migrated):

- every kustomization it deploys has to build, e.g. a missing `orchestration/kubernetes/configmap/nginx.yaml` stops the deployment
- a placeholder that was not replaced (`{{NAME}}`, usually a variable missing in `VARS`) in an image stops the deployment, a placeholder anywhere else is reported as a warning
- the RabbitMQ management `Ingress` without a hostname stops the deployment, see [Publish the RabbitMQ management](#publish-the-rabbitmq-management)
- `deploy/consumers.yaml` without `deploy/parts/consumers.sh` sourced in `deploy-project.sh` stops the deployment, see [Consumers](#consumers)
- `TTFB_PROBES` without `deploy/parts/probes.sh` sourced in `deploy-project.sh` stops the deployment (unless `TTFB_PROBES_ENABLED=0`), and so do a TTFB probe the cluster refuses in a dry run and an existing probe that would not keep its series when taken over (the result is printed as `Check TTFB probes`), see [Enable TTFB monitoring](#enable-ttfb-monitoring-prometheus-probe)
- a resource of a [switched off component](#deploy-without-the-storefront-rabbitmq-or-gotenberg) stops the deployment, and the configuration still relying on the component is reported as a warning: an nginx upstream of the Storefront, environment variables pointing at the RabbitMQ or Gotenberg of the project

Nothing is printed when everything is fine, except the line `Check TTFB probes [OK]` of a project with TTFB probes.

## Resources that are no longer deployed

`kubectl apply` never deletes anything, so a resource an earlier deployment applied stays in the namespace when the deployment no longer deploys it. The deployment does not delete such resources automatically, a wrong setting must not delete anything. At its end it lists those that still exist, with the command deleting them:

```
[WARNING] The namespace still contains resources of earlier deployments that this deployment does not deploy (see README.md):
    ingress.networking.k8s.io/rabbitmq-domain
They are not deleted automatically. Delete them once they are not needed:
    kubectl delete --namespace=my-project-production ingress.networking.k8s.io/rabbitmq-domain
```

There are two exceptions. The Horizontal pod autoscalers of the consumers of a project with `deploy/consumers.yaml` that are no longer deployed are deleted by the deployment,
because an autoscaler left behind would keep scaling a consumer that has static replicas again, see [Enable consumer autoscaling](#enable-consumer-autoscaling).
The TTFB probes created by the package that are no longer configured are deleted as well, because a probe left behind would keep measuring a page nobody asked for, see [Enable TTFB monitoring](#enable-ttfb-monitoring-prometheus-probe).

These resources are looked for:

- the resources of a [switched off component](#deploy-without-the-storefront-rabbitmq-or-gotenberg):
  - Storefront: `deployment.apps/storefront`, `service/storefront`, `horizontalpodautoscaler.autoscaling/storefront`
  - RabbitMQ: `statefulset.apps/rabbitmq`, `service/rabbitmq`, `ingress.networking.k8s.io/rabbitmq-domain` and `persistentvolumeclaim/rabbitmq-data-rabbitmq-0`, which holds the data of RabbitMQ including the messages that were not consumed yet
  - Gotenberg: `deployment.apps/gotenberg`, `service/gotenberg`
- the RabbitMQ management `Ingress` (`rabbitmq-domain`) when the management is not published

## Customize deployment

You can override Kubernetes manifests by placing your custom manifests into `app/orchestration/kubernetes/` in your project.

*You need to mirror folders to be able to override manifests*

An overridden manifest replaces the manifest of the package as a whole, so it does not get the later changes of the package (an image upgraded because of a vulnerability, a new volume, a new resource of a kustomization). To change only a part of a manifest or to deploy additional manifests, use a [patch or an additional resource](#patch-a-manifest-or-add-a-resource) instead.

### Patch a manifest or add a resource

Manifests placed into these directories of your project are added to the kustomizations of the package automatically, you do not need to override any `kustomization.yaml`:

- `app/orchestration/kubernetes/patches/<target>/` - [strategic merge patches](https://kubectl.docs.kubernetes.io/references/kustomize/kustomization/patches/) of the manifests of the target. A patch contains only the fields it changes and identifies the patched resource by its `apiVersion`, `kind` and `metadata.name`
- `app/orchestration/kubernetes/resources/<target>/` - additional manifests deployed together with the target

| Target                                            | Kustomization                                               | Contains                                                                                     |
|:--------------------------------------------------|:------------------------------------------------------------|:---------------------------------------------------------------------------------------------|
| `webserver`                                       | `kustomize/webserver`                                       | PHP-FPM with the webserver, Storefront and the ingresses                                     |
| `cron`                                            | `kustomize/cron`                                            | cron, deployed after the application is migrated                                             |
| `migrate-application/continuous-deploy`           | `kustomize/migrate-application/continuous-deploy`           | Redis, RabbitMQ, Gotenberg, consumers and the migration job, deployed before the migrations  |
| `migrate-application/first-deploy`                | `kustomize/migrate-application/first-deploy`                | the same for the first deployment (`FIRST_DEPLOY=1`)                                         |
| `migrate-application/first-deploy-with-demo-data` | `kustomize/migrate-application/first-deploy-with-demo-data` | the same for the first deployment with demo data (`FIRST_DEPLOY_LOAD_DEMO_DATA=1`)           |
| `migrate-application`                             | all three `migrate-application` kustomizations              |                                                                                              |

- `.yaml` and `.yml` files are added in alphabetical order, the files placed directly in `migrate-application/` before the files of its subdirectories, so a patch of a single kustomization is applied after a patch of all three. Files and directories starting with a dot are ignored
- an unknown directory (e.g. a typo in the target), a file placed directly in `patches/` or `resources/` and a file with another extension stop the deployment
- the manifests are added when `kubernetes-variables.sh` is loaded in `deploy-project.sh`. The placeholders available in every manifest (`{{TAG}}`, `{{PROJECT_NAME}}`, the variables listed in `VARS`, ...) are replaced in them and the changed kustomizations are built right away, so a patch of a resource that does not exist or an invalid manifest stops the deployment before anything is deployed
- patches are applied when the manifests are built, so they override the values set by the deployment (e.g. the CPU requests lowered outside production)
- an overridden `kustomization.yaml` of the target works as well, the manifests are added to it
- a patch of resources that are not deployed - those of a [switched off component](#deploy-without-the-storefront-rabbitmq-or-gotenberg) or the RabbitMQ management `Ingress` that is [not published](#publish-the-rabbitmq-management) - is not applied (kustomize would fail on it), the deployment lists it. A file patching such a resource together with others stops the deployment, split it

For example, an init container generating the error pages of the application before it starts:

```yaml
# app/orchestration/kubernetes/patches/webserver/grunt-init-container.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
    name: webserver-php-fpm
spec:
    template:
        spec:
            initContainers:
                -   name: copy-source-codes-to-volume
                -   name: grunt
                    image: "{{TAG}}"
                    workingDir: /var/www/html
                    command: ["sh", "-c", "./phing grunt error-pages-generate"]
                    volumeMounts:
                        -   name: source-codes
                            mountPath: /var/www/html
```

A strategic merge patch merges the lists of named items (containers, init containers, volumes, volume mounts, environment variables, ...) by their name: an item with a new name is added, the fields of an item with an existing name are changed and the other items stay as they are. Other lists (e.g. `command` or `args`) are replaced. This way you change a field of an existing container or add a volume - here mounting a `ConfigMap` added by `resources/webserver/configmap-robots-txt.yaml` into the webserver container:

```yaml
# app/orchestration/kubernetes/patches/webserver/robots-txt.yaml
apiVersion: apps/v1
kind: Deployment
metadata:
    name: webserver-php-fpm
spec:
    template:
        spec:
            volumes:
                -   name: robots-txt
                    configMap:
                        name: robots-txt
            containers:
                -   name: php-fpm
                -   name: webserver
                    volumeMounts:
                        -   name: robots-txt
                            mountPath: /var/www/html/web/robots.txt
                            subPath: robots.txt
```

> [!IMPORTANT]
> A patch moves the items of a list it mentions to the beginning of the list, in the order of the patch. It matters for init containers, which run one by one in this order, and for containers: the deployment runs its commands (`kubectl exec`) in the first container of the PHP-FPM and cron pods. List the items that have to stay in front by their name only, as `copy-source-codes-to-volume` and `php-fpm` in the examples above. The deployment stops when a patch changes the first container of the PHP-FPM or cron pod.

Only strategic merge patches are supported. JSON patches (RFC 6902) need a `target` in the kustomization, use an overridden `kustomization.yaml` for them.

#### Environment variables of your containers

The variables of `ENVIRONMENT_VARIABLES` are given to the consumers, PHP-FPM, cron (and the environment of its jobs) and the migration jobs, the variables of `STOREFRONT_ENVIRONMENT_VARIABLES` to the Storefront (unless it is [switched off](#deploy-without-the-storefront-rabbitmq-or-gotenberg)). A container you add, e.g. the `grunt` init container above, gets them as well when you list it in `deploy-project.sh` before `environment-variables.sh` is loaded:

```diff
  declare -A ENVIRONMENT_VARIABLES=(
      ...
  )

+ ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
+     "patches/webserver/grunt-init-container.yaml:grunt"
+     "patches/webserver/geoip-init-container.yaml:download-geoip-database:GEOIP_ACCOUNT_ID,GEOIP_LICENSE_KEY"
+ )
+
+ STOREFRONT_ENVIRONMENT_VARIABLES_EXTRA_CONTAINERS=(
+     "patches/webserver/storefront-translations-init-container.yaml:download-translations"
+ )
```

- every item is `<manifest>:<container>[:<variables>]`: the path of the manifest relative to `app/orchestration/kubernetes/`, the name of a container or an init container of its pod template (`spec.template.spec`) and optionally a comma-separated list of the variables the container gets, otherwise it gets all of them. It works for patches, additional resources and any other manifest of your project
- the variables are added to the end of the `env` of the container: a variable with an empty value is skipped (as for the containers of the package) and a variable the container already defines in the manifest is kept as it is. The Storefront variables do not include the variables of the domains (`DOMAIN_HOSTNAME_*`, ...) the deployment adds to the Storefront container
- a manifest that does not exist, a container that is not in the manifest, a listed variable that is not defined and an array defined after `environment-variables.sh` is loaded stop the deployment
- the manifest is edited by yq, so its placeholders have to be quoted (`image: "{{TAG}}"`), the deployment stops otherwise
- the containers are given the variables also when the Storefront is switched off: a container of a patch that is not applied is not deployed anyway, a container deployed otherwise gets what you listed

### Deploy without the Storefront, RabbitMQ or Gotenberg

The Storefront, RabbitMQ and Gotenberg are deployed by default. A project that does not have some of them (e.g. an older application whose front end is rendered by the application itself) switches them off in `deploy-project.sh` or by CI/CD variables, they are read when the project is deployed:

```diff
  function deploy() {
      ...
      ENABLE_AUTOSCALING=true
+     STOREFRONT_ENABLED=0
+     RABBITMQ_ENABLED=0
+     GOTENBERG_ENABLED=0
  ...
```

A switch is `1` (the default) or `0`, anything else (e.g. `false`) stops the deployment. Nothing is deployed for a switched off component, and the deployment neither waits for it, scales it nor cleans it:

| Switch                 | Not deployed                                                     | Also                                                                                                                                                                                                                  |
|:-----------------------|:-----------------------------------------------------------------|:----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `STOREFRONT_ENABLED=0` | the Storefront `Deployment`, `Service` and autoscaler             | the deployment waits only for PHP-FPM and does not clean the cache of the Storefront (`clean-redis-storefront`); `STOREFRONT_ENVIRONMENT_VARIABLES`, `STOREFRONT_CPU_REQUEST` and `MIN/MAX_STOREFRONT_REPLICAS` are not used |
| `RABBITMQ_ENABLED=0`   | the RabbitMQ `StatefulSet`, `Service` and the management `Ingress` | `deploy/parts/domain-rabbitmq-management.sh` does nothing; the consumers are deployed, their transports have to use another broker or e.g. `doctrine://default`                                                          |
| `GOTENBERG_ENABLED=0`  | the Gotenberg `Deployment` and `Service`                         |                                                                                                                                                                                                                       |

Check these files of your project:

- `orchestration/kubernetes/configmap/nginx.yaml`: without the Storefront it must not proxy to `storefront:3000`, as the `nginx.yaml` of project-base does. nginx does not start when it cannot resolve the host of an upstream, and it runs in the pod of PHP-FPM: the new pods would never become ready and the deployment would fail after the migrations. It may seem to work while the `storefront` service of an earlier deployment still exists, so change it before you delete the Storefront left behind. The deployment warns when the webserver kustomization refers to `storefront:<port>`
- `VARS` of `deploy-project.sh`: every variable listed there has to be set. The placeholders of a switched off component are not needed, remove `STOREFRONT_TAG` (without the Storefront) or `RABBITMQ_DEFAULT_USER`, `RABBITMQ_DEFAULT_PASS` and `RABBITMQ_IP_WHITELIST` (without RabbitMQ) from `VARS`, and the CI/CD variables are not needed either
- `ENVIRONMENT_VARIABLES`: `MESSENGER_TRANSPORT_DSN` must not point at the RabbitMQ of the project (`amqp://...@rabbitmq:5672/...`) without it, nor `GOTENBERG_DSN` at `http://gotenberg:3000` without Gotenberg. The deployment warns about environment variables pointing at the host `rabbitmq` or `gotenberg` of a switched off component, but it does not stop, the host may be provided otherwise
- overridden `kustomization.yaml` files: the manifests of a switched off component are removed from them when they are listed under the paths of the package (e.g. `../../deployments/storefront.yaml`). A kustomization deploying a resource of the component otherwise (another path, a copy of the manifest) stops the deployment
- patches in `orchestration/kubernetes/patches/`: a patch of a resource of a switched off component is not applied, the deployment lists it, see [Patch a manifest or add a resource](#patch-a-manifest-or-add-a-resource)
- a fork or a patch of `deploy/parts/deploy.sh`, or an overridden kustomization, that only removes a component can be dropped. `USING_STOREFRONT` of the former deployment is not used, the deployment warns when it is set

Switching a component off on an existing environment does not delete what an earlier deployment deployed, see [Resources that are no longer deployed](#resources-that-are-no-longer-deployed). Delete it by the printed command once it is not needed. The persistent volume claim of RabbitMQ holds the messages that were not consumed yet, make sure its queues are empty before you delete it.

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

### Consumers

Consumers are Symfony Messenger workers (`messenger:consume`) deployed as `consumer-<name>` deployments.
By default they are declared in the `DEFAULT_CONSUMERS` array in `deploy-project.sh` in the format `<name>:<transports separated by space>:<replicas>`,
e.g. `"product-recalculation:product_recalculation_priority_high product_recalculation_priority_regular:1"`.
This keeps working unchanged, but autoscaling cannot be declared there. For that, declare the consumers in `consumers.yaml` instead.

#### Declare consumers in consumers.yaml

1. Source the new part in the `deploy()` function of `deploy-project.sh` before `environment-variables.sh`,
   which injects the environment variables into the generated consumer deployments. The deploy fails before anything is deployed
   when the part is sourced too late, or when `consumers.yaml` exists and the part is not sourced at all:

   ```diff
   ...
       source "${DEPLOY_TARGET_PATH}/parts/domain-rabbitmq-management.sh"
   +   source "${DEPLOY_TARGET_PATH}/parts/consumers.sh"
       source "${DEPLOY_TARGET_PATH}/parts/environment-variables.sh"
   ...
   ```

2. Move the consumer declaration from `DEFAULT_CONSUMERS` to `app/deploy/consumers.yaml` and remove the moved consumers from the array in `deploy-project.sh`
   (remove the whole array when all consumers are moved):

   ```yaml
   consumers:
       -   name: product-recalculation                   # deployment is named consumer-<name>
           transports: [product_recalculation_priority_high, product_recalculation_priority_regular]
           replicas: 1                                   # static replica count, used when consumer autoscaling is disabled
           autoscaling:                                  # optional, omit for a consumer with static replicas only
               minReplicas: 1                            # 0 allowed on a cluster with the HPAScaleToZero feature gate
               maxReplicas: 8                            # must be greater than minReplicas
               threshold: 500                            # target count of ready messages per pod
               queues: [product_recalculation_priority_high, product_recalculation_priority_regular]   # optional, defaults to transports
       -   name: email
           transports: [email_transport]
           replicas: 1
   ```

   | Field                     | Meaning                                                                                                                                                       |
   |:--------------------------|---------------------------------------------------------------------------------------------------------------------------------------------------------------|
   | `name`                    | Name of the deployment `consumer-<name>`: lowercase letters, digits and dashes, starting and ending with a letter or digit, at most 54 characters               |
   | `transports`              | Non-empty list of Symfony Messenger transport names passed to `messenger:consume` (same character rules as `autoscaling.queues`)                              |
   | `replicas`                | Required even with an `autoscaling` block: static replica count (integer, `0` allowed) used when consumer autoscaling is disabled                            |
   | `autoscaling`             | Optional, omit it for a consumer that should always run with the static `replicas`                                                                            |
   | `autoscaling.minReplicas` | Lower bound of the autoscaler; `0` scales the consumer to zero pods while its queues are empty, see [Scale a consumer to zero](#scale-a-consumer-to-zero) for what it needs |
   | `autoscaling.maxReplicas` | Upper bound of the autoscaler, must be greater than `minReplicas`                                                                                              |
   | `autoscaling.threshold`   | Target count of ready messages per pod, see [Enable consumer autoscaling](#enable-consumer-autoscaling)                                                        |
   | `autoscaling.queues`      | Non-empty list of RabbitMQ queue names watched by the autoscaler, defaults to `transports` - set it when the queue name differs from the transport name (see `config/packages/messenger.yaml`); letters, digits, `_`, `.` and `-`, starting and ending with a letter or digit, at most 63 characters |

> [!IMPORTANT]
> Consumer names must be unique across `consumers.yaml`, `DEFAULT_CONSUMERS` and the hand-written `consumer-<name>.yaml` deployments
> in `orchestration/kubernetes/deployments`. The deploy fails when a name from `consumers.yaml` is already declared in one of the other two;
> consumers with different names are deployed side by side.

The file is read during deploy, so changing replicas or thresholds does not need a rebuild of the image.
The whole declaration, including the autoscaling blocks, is validated on every deploy even when
`ENABLE_CONSUMER_AUTOSCALING` is not set. A mistake in the file therefore fails on any environment,
not only on the one with autoscaling enabled. Unknown keys of a consumer and of its `autoscaling` block are refused as well, so a misspelled key is not silently ignored.
Write the numbers in decimal and quote the transport and queue names that YAML would read as something other than a string (`"123"`, `"true"`).

Every deploy of a project with `consumers.yaml` lists the Horizontal pod autoscalers of the consumers and deletes those no longer deployed,
even on environments without autoscaling. The deploy account therefore needs `list` and `delete` permissions on `horizontalpodautoscalers` in the namespace of the project.

#### Enable consumer autoscaling

Consumers with an `autoscaling` block can be scaled by the count of messages waiting in their RabbitMQ queues instead of running a static number of replicas.
Each of them gets a Horizontal pod autoscaler (`autoscaling/v2`) over the external metric `rabbitmq_queue_backlog` (ready messages only),
summed over all `queues` of the consumer.

> [!IMPORTANT]
> The autoscalers need the external metric `rabbitmq_queue_backlog` from the External Metrics API of the cluster: the count of ready messages
> of a queue, with the label `queue` and limited to the namespace of the project. It is not a part of this package. With
> [prometheus-adapter](https://github.com/kubernetes-sigs/prometheus-adapter) and the per-queue metrics of the `rabbitmq_prometheus` plugin
> (`rabbitmq_detailed_queue_messages_ready` from `/metrics/detailed?family=queue_coarse_metrics` on the port 15692, exposing the port is all the package does)
> scraped by Prometheus with the `namespace` label it is this rule in the values of the prometheus-adapter Helm chart
> (in the configuration file of the adapter itself the list is named `externalRules`):
>
> ```yaml
> rules:
>     external:
>         -   seriesQuery: rabbitmq_detailed_queue_messages_ready{namespace!="",queue!=""}
>             name:
>                 matches: ^rabbitmq_detailed_queue_messages_ready$
>                 as: rabbitmq_queue_backlog
>             resources:
>                 overrides:
>                     namespace:
>                         resource: namespace
>             metricsQuery: max by (queue) (<<.Series>>{<<.LabelMatchers>>})
> ```
>
> Without the metric the autoscaler reports `ScalingActive: False` and stops scaling in both directions: the consumer keeps the replica count it has
> (only raised to `minReplicas` or lowered to `maxReplicas`), while the deploy itself succeeds. Check `kubectl describe hpa consumer-<name>` after enabling the autoscaling.

Set `ENABLE_CONSUMER_AUTOSCALING=true` as an environment variable of the environments that should scale (e.g. production only, default is `false`):

- enabled: an autoscaler is deployed for every consumer with an `autoscaling` block and `replicas` is omitted from its deployment, so the autoscaler owns the replica count
- disabled: consumers run with the static `replicas`, so the variable works as a kill switch

Existing autoscalers are updated in place by the deploy. An autoscaler of a consumer that lost its `autoscaling` block, was renamed
or of an environment where `ENABLE_CONSUMER_AUTOSCALING` was set back to `false` is deleted right before the configuration is applied
(`kubectl apply` does not prune). A deploy that fails earlier never touches them.

Before the crons are locked and the application is migrated, the deploy of a project with `consumers.yaml` checks that it can list the autoscalers
and delete those no longer deployed, and lets the API server validate the generated ones (`kubectl apply --dry-run=server`).
An autoscaler the cluster would reject, or a missing permission, therefore fails the deploy while only the namespace and its secrets
have been prepared: the crons are not locked and nothing of the application is changed.

`kubectl apply` does not prune the deployments either: a renamed consumer leaves its old deployment `consumer-<old name>` behind, delete it manually
(this applies to `DEFAULT_CONSUMERS` as well). The autoscalers are cleaned up only while `consumers.yaml` exists. Before removing the file altogether,
deploy once with `ENABLE_CONSUMER_AUTOSCALING=false`, or delete them manually (`kubectl delete hpa --namespace=<namespace> -l consumer-autoscaling=true`),
otherwise they keep overriding the static replicas.

> [!NOTE]
> The first deploy of a consumer with an autoscaler (after enabling the flag or after adding its `autoscaling` block) drops it to 1 replica:
> removing `replicas` from a deployment that was previously applied with a static count makes the API server fall back to the default
> and the other pods are terminated (each gets up to 300 s to finish its current message). The autoscaler then sets the count from the queue backlog (at least `minReplicas`),
> not from the previous static `replicas`. Do it outside of peak hours if that matters. Later deploys keep the replicas set by the autoscaler.

`threshold` is the target count of ready messages per pod. A useful rule of thumb is the count of messages one pod processes in about a minute (per-pod throughput × 60 s):
with a threshold of `500` and 2000 ready messages the autoscaler runs 4 pods, with an empty queue it scales down to `minReplicas`.
Queues filled in batches (tens of thousands of messages at once) reach `maxReplicas` right away with any reasonable threshold; there, `maxReplicas` is what matters.
Scale-up starts without a stabilization window and adds at most 100 % of the pods or 4 pods, whichever is more, every 30 seconds, but the autoscaler reacts to the metric,
which is as old as the scrape interval of Prometheus (expect 1 to 2 minutes). Scale-down starts after 5 minutes of stabilization and removes at most 1 pod per 2 minutes.

Only ready messages are counted: the messages waiting for a retry in the `delay_*` queues of Symfony Messenger and the messages the workers are currently handling are not.

A scale-down does not know which worker is busy: the removed pod may be in the middle of a message and gets `terminationGracePeriodSeconds` (300 s) to finish it.
Do not autoscale consumers whose messages take longer than that.

#### Scale a consumer to zero

`autoscaling.minReplicas: 0` stops all pods of a consumer while its queues are empty and starts the first one when a message arrives.

- It needs the `HPAScaleToZero` [feature gate](https://kubernetes.io/docs/reference/command-line-tools-reference/feature-gates/) of Kubernetes,
  enabled on both kube-apiserver and kube-controller-manager. It is disabled by default up to Kubernetes 1.36 and enabled by default since 1.37,
  so on an older cluster ask your administrator whether it is turned on. Without it the API server rejects the autoscaler and the deploy fails
  on the check before the crons are locked.
- With an empty queue even the last pod is stopped by the scale-down, at the earliest after the 5 minutes of stabilization and
  possibly in the middle of a message. Do not use `0` for consumers whose messages take longer than a few minutes.
- A consumer scaled to zero stays at zero while the metric is not available.

The scaling behavior and the metric name live in `kubernetes/manifest-templates/consumer-hpa.template.yaml` and can be overridden in `orchestration/kubernetes/manifest-templates/` as any other manifest.
Keep the label `consumer-autoscaling: "true"` in an overridden template, the deploy recognizes the autoscalers it manages (and deletes the stale ones) by it.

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

   The variables are given to the consumers, PHP-FPM, cron and the migration jobs, see [Environment variables of your containers](#environment-variables-of-your-containers) to give them to a container of your own.

### Publish the RabbitMQ management

The management of RabbitMQ is published on `rabbitmq.<first domain>` (or the hostname set in `RABBITMQ_DOMAIN_HOSTNAME`) when `deploy-project.sh` loads `deploy/parts/domain-rabbitmq-management.sh` before `deploy/parts/kubernetes-variables.sh`. The access can be restricted to `RABBITMQ_IP_WHITELIST`.

Without the part, the management is not published. The `Ingress` of the management (`kubernetes/ingress/ingress-rabbitmq.yaml`) has no hostname then, it would be a catch-all of the ingress class, so it is removed from the webserver kustomization (also from an overridden one, if it lists it as `../../ingress/ingress-rabbitmq.yaml`). An `Ingress` without a hostname that remains in a kustomization stops the deployment, and the one applied by an earlier deployment is [reported](#resources-that-are-no-longer-deployed).

### Set custom versions of the images

The images of the services deployed by the package are set by variables. Each variable holds the whole image (repository and tag):

| Variable                 | Default                          |
|--------------------------|----------------------------------|
| `NGINX_VERSION`          | `nginx:1.31-alpine`              |
| `REDIS_VERSION`          | `redis:7.4-alpine`               |
| `REDIS_EXPORTER_VERSION` | `oliver006/redis_exporter`       |
| `RABBITMQ_VERSION`       | `rabbitmq:4.1-management-alpine` |
| `GOTENBERG_VERSION`      | `gotenberg/gotenberg:8`          |

To deploy another version (e.g. to fix a vulnerability before a new version of this package is released, or to stay on a version your project is tested with), add the variable to `deploy-project.sh`:

```diff
  ...
  BASIC_AUTH_PATH="${BASE_PATH}/deploy/basicHttpAuth"
  DEPLOY_TARGET_PATH="${BASE_PATH}/var/deployment/deploy"
+ NGINX_VERSION='nginx:1.31.2-alpine'
+ REDIS_VERSION='redis:7.2-alpine'

  function deploy() {
  ...
```

or set it as a CI/CD variable of the project, which needs no change of the code. A variable that is not set uses the default of the installed version of the package, so the defaults change when the package is upgraded.

The variables have no effect on a manifest your project overrides with the image written directly in it.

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
  - `MIN_STOREFRONT_REPLICAS` (not used when the Storefront is switched off)
  - `MAX_STOREFRONT_REPLICAS` (not used when the Storefront is switched off)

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

  The check of the websites at the end of the deployment signs in to these domains by `HTTP_AUTH_CREDENTIALS`, see [Change HTTP auth](#change-http-auth).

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

The deployment can generate [Prometheus Operator](https://prometheus-operator.dev/) `Probe` objects that measure the time to first byte of selected pages.

The cluster has to meet these prerequisites (the values are fixed in `kubernetes/manifest-templates/probe.template.yaml`, override the template in `orchestration/kubernetes/manifest-templates/` if your cluster differs):

- Prometheus Operator with the `Probe` CRD (`monitoring.coreos.com/v1`) supporting the `spec.scrapeClass` field (v0.72.0 or newer; the relabelings of a scrape class are applied to probes since v0.73.0, its metric relabelings since v0.75.0)
- Prometheus selecting the `Probe` objects of the project namespace; when it selects them by labels (`probeSelector`), add the labels to the template
- blackbox exporter reachable at `prometheus-blackbox-exporter.monitoring.svc.cluster.local:9115`, or at the address set by `TTFB_PROBES_PROBER_URL`
- module `http_ttfb` defined in the blackbox exporter configuration
- scrape class `ttfb` defined in the `Prometheus` resource
- the account used for the deployment allowed to `get`, `list`, `create`, `patch` and `delete` `probes.monitoring.coreos.com` in the project namespace

The probes are applied together with the webserver. Before the crons are locked (see [Checks before the deployment](#checks-before-the-deployment)) the deployment therefore lists the probes of the namespace and asks the cluster to validate the generated probes and the deletion of the probes no longer configured as a dry run.
A cluster without the `Probe` CRD, a missing permission or a probe refused by the cluster stops the deployment there.
A probe the cluster accepts may still measure nothing: Prometheus Operator leaves out a probe with an unknown scrape class or without the labels Prometheus selects by, and an unknown module fails every measurement.

Declare the associative array `TTFB_PROBES` in the `deploy()` function of `deploy-project.sh` (e.g. right after `DOMAINS`) and add `source "${DEPLOY_TARGET_PATH}/parts/probes.sh"` right before the `source` of `deploy.sh` (it has to be after `kubernetes-variables.sh`). The keys of the array are the probe types, its values the URL paths:

```diff
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
          DOMAIN_HOSTNAME_2
      )

+     declare -A TTFB_PROBES=(
+         ["Homepage"]="/"
+         ["Detail"]="/some/product-path"
+         ["Pre-list"]="/some/category-path"
+     )
+
      ...
+     source "${DEPLOY_TARGET_PATH}/parts/probes.sh"
      source "${DEPLOY_TARGET_PATH}/parts/deploy.sh"
  }
```

The array has to be declared in the function that sources the parts and before `probes.sh` is sourced, `TTFB_PROBES` changed after it stops the deployment (unless `TTFB_PROBES_ENABLED=0`). Optional variables, set them next to the array:

- `TTFB_PROBES_DOMAIN=DOMAIN_HOSTNAME_2` - the name of the variable with the probed domain (default `DOMAIN_HOSTNAME_1`)
- `TTFB_PROBES_PROBER_URL=blackbox-exporter.observability.svc.cluster.local:9115` - the address of the blackbox exporter (`spec.prober.url` of every probe), when it differs from the one in the probe template
- `TTFB_PROBES_ENABLED=0` - switches the probes off (also as a CI/CD variable): `TTFB_PROBES` is not read, no probe is generated and the deployment neither checks nor deletes any probe in the cluster, the probes deployed before stay. A switch is `1` (the default) or `0`, anything else stops the deployment

The probed URL is `https://<domain><path>`. The path is appended as it is written, only a missing leading slash is added: an empty path probes `https://<domain>`, `/` probes `https://<domain>/`.
For a domain without a path both are the same HTTP request, so either works and `"/"` is the recommended way to write the homepage.
They differ only when the value of the domain variable contains a path (e.g. `www.example.com/cs`): then `""` probes `https://www.example.com/cs` and `"/"` probes `https://www.example.com/cs/`.
Write the paths exactly as the pages are served, including the trailing slash: a probe that is redirected (e.g. to the path with a trailing slash) measures the redirect as well, or fails, depending on the configuration of the blackbox exporter module.
When you take over an existing probe, write the path as it is in its URL instead, see [Take over probes that already exist](#take-over-probes-that-already-exist).

The probe type may contain only letters and digits, optionally separated by single hyphens (e.g. `Homepage`, `Pre-list`), and may be at most 58 characters long.
Types must be unique regardless of letter case (`Detail` and `detail` would both create `ttfb-detail`), and `TTFB_PROBES` has to be declared by `declare -A`, otherwise the deployment stops while the probes are being prepared.
The type is used unchanged as the `type` label of the metrics. The `Probe` object is named `ttfb-<lowercased type>` (e.g. `ttfb-pre-list`), its job name is `ttfb` and its `project` label is the part of `PROJECT_NAME` before the first dash.

Probes are generated only when the environment of the project (the second dash-separated part of `PROJECT_NAME`) is `prod`, e.g. `myproject-prod`.
The value of `RUNNING_PRODUCTION` does not affect whether the probes are generated, it only affects HTTP auth.
In other environments no probes are generated and the deployment neither checks nor deletes any probe in the cluster.
When `TTFB_PROBES` is set and `deploy/parts/probes.sh` is not sourced, the deployment stops before anything is deployed, unless the probes are switched off by `TTFB_PROBES_ENABLED=0`.

If the domain is behind HTTP auth (`RUNNING_PRODUCTION` is not `1` or the domain is listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`), `HTTP_AUTH_CREDENTIALS` (in the `username:password` format) is automatically URL-encoded and embedded into the probe URL.
Note that the credentials are then readable in plain text by anyone who can read the `Probe` objects of the namespace, the configuration and the targets of Prometheus, or the logs and the web interface of the blackbox exporter. Prometheus Operator also copies the probe URL into the `instance` label of the measured series, so the credentials are readable to whoever can query Prometheus, unless the scrape class `ttfb` rewrites that label. They are also printed to the job log with `DISPLAY_FINAL_CONFIGURATION=1`.
They are in the URL because the `basicAuth` and `authorization` fields of a `Probe` authenticate the request of Prometheus to the blackbox exporter, not the request of the exporter to the page; the only other way would be a blackbox exporter module per project, which is configuration of the cluster.

A probe that cannot be generated is skipped with a warning: an invalid type, a URL instead of a path, a `TTFB_PROBES_DOMAIN` that is not the name of a set variable, HTTP auth without `HTTP_AUTH_CREDENTIALS`, or a missing probe template.

Generated `Probe` objects are labeled with `app.kubernetes.io/managed-by: shopsys-deployment`, `app.kubernetes.io/component: ttfb-probe` and `app.kubernetes.io/name: ttfb-<lowercased type>`.
Every deployment deletes the probes with these labels that are no longer configured (after the webserver is applied), so a removed or renamed probe type (or emptying or removing `TTFB_PROBES`) is cleaned up from the cluster automatically.
`Probe` objects without these labels (e.g. created manually) are never deleted.
When any configured probe is skipped with a warning, nothing is deleted in that deployment, so a configuration mistake does not remove probes that are already deployed.
When no probe is generated, a cluster without the `Probe` CRD or a missing permission does not stop the deployment (`[SKIP]`).
Once the `source` of `deploy/parts/probes.sh` is removed from `deploy-project.sh`, the deployment does not touch the probes at all, delete them yourself:

```sh
kubectl delete probes.monitoring.coreos.com --namespace=<namespace> --selector=app.kubernetes.io/managed-by=shopsys-deployment,app.kubernetes.io/component=ttfb-probe
```

Only the template can be customized: the deployment sets the name, the labels above, the URL and the `project` and `type` labels of each probe, and `spec.prober.url` when `TTFB_PROBES_PROBER_URL` is set, everything else comes from the template. The patches of `orchestration/kubernetes/patches/webserver/` cannot change the generated probes, a patch of a probe stops the deployment.

#### Take over probes that already exist

When the pages are already measured by `Probe` objects created by other means (by hand, from a repository of the infrastructure), the deployment takes them over, so the metrics continue in the same series and no page is measured twice.

An existing probe is taken over when it is in the namespace of the project and its name equals the name of a generated probe (`ttfb-<lowercased type>`). The generated probe is applied over it by `kubectl apply`: the fields of the template and the labels of the package are set, the fields the template does not have stay. The exception is a probe that was itself created by `kubectl apply`, it loses what its last `kubectl apply` set and the generated probe does not have. The check reports it: a lost label of the object is a warning (Prometheus may select the probes by it), a lost label of the target or lost relabelings would change the series and stop the deployment. Add such fields to the probe template.
A probe named otherwise cannot be taken over. It is left untouched, as is every existing probe created by other means that is not configured in `TTFB_PROBES`.

1. Read the existing probes: `kubectl get probes.monitoring.coreos.com --namespace=<namespace> -o yaml`.
2. Configure `TTFB_PROBES` after them, so the series keep their labels: the types as they are in the `type` label of the existing probes including the letter case (`Pre-list` for `ttfb-pre-list` with `type: Pre-list`), the domain they probe and the paths as they are in their URLs (an empty path for `https://<domain>`, `/` for `https://<domain>/`). The job name (`ttfb`) and the `project` label have to match what the package generates. Where Prometheus keeps the URL in the `instance` label, a changed URL starts new series as well.
3. If the probes are managed by another tool (Helm, Argo CD, Flux), make it give them up without deleting them first (`helm.sh/resource-policy: keep`, `Prune=false`, `prune: disabled`), otherwise it deletes or reverts them. Probes created by hand need nothing.
4. Deploy. The check before the crons are locked prints what happens to the probes of the namespace:

    ```
    Check TTFB probes [OK]
        ttfb-homepage is in the namespace already and was not created by this package, it is taken over
        [WARNING] ttfb-homepage loses metadata.labels.release (set by its last kubectl apply, the generated probe does not have it). If Prometheus selects the probes by it, the page is no longer measured: add it to the probe template
        ttfb-detail is in the namespace already and was not created by this package, it is taken over
        ttfb-detail probes https://www.example.com/sample-product instead of https://***@www.example.com/
        ttfb-category was not created by this package and is not configured in TTFB_PROBES, it is left untouched (add its type to TTFB_PROBES to take it over)
        [WARNING] myproject-pre-list was not created by this package and measures the same series as ttfb-pre-list (job ttfb, project myproject, type Pre-list), the page is measured twice until myproject-pre-list is deleted
        ttfb-old is no longer configured, it is deleted
    ```

    A probe that would not keep its series when taken over (another job name, `project` or `type` label, typically another letter case of the type, or a lost label of its target) stops the deployment there, nothing is taken over:

    ```
    Check TTFB probes [ERROR]

        ttfb-homepage is in the namespace already and was not created by this package, it is taken over
        [ERROR] ttfb-detail would change from "job ttfb, project myproject, type detail" to "job ttfb, project myproject, type Detail" and its metrics would start as new series. Write its type in TTFB_PROBES as the existing probe has it to keep its series, or delete ttfb-detail from the cluster to start new ones
    ```

    A warning does not stop the deployment, an error does. The other lines are informational, nothing is printed about a probe that stays as it is. The check does not print the credentials of a URL.
5. Check the result: `kubectl get probes.monitoring.coreos.com --namespace=<namespace> --show-labels`, and that the series continue in Prometheus (`probe_success{job="ttfb"}`).

A probe that was taken over belongs to the package from then on: the deployment deletes it once its type is removed from `TTFB_PROBES`.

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

If your site is using Cloudflare, the origin can be reached through Cloudflare only:

1. Enable the protection by setting the environment variable `USING_CLOUDFLARE=1`.
2. By default, ALL domains are protected. If you need to exclude specific domains (e.g., a domain that is not behind Cloudflare), add them to the `CLOUDFLARE_EXCLUDED_DOMAINS` array:
   ```diff
   ...
   +   CLOUDFLARE_EXCLUDED_DOMAINS=(
   +       DOMAIN_HOSTNAME_2  # This domain stays reachable directly on the origin
   +   )
   ...
   ```

The ingresses of every protected domain (`eshop-domain-*` and the MCP ingress `eshop-mcp`) then start its `configuration-snippet` with

```nginx
if ($proxy_protocol_addr_trusted = 0) { return 403; }
```

so a request sent directly to the origin gets 403, before any redirect and before the HTTP auth. The HTTP auth with `WHITELIST_IPS` works as before for the requests coming through Cloudflare.

Requirements on the ingress controller of the cluster:

- ingress-nginx 1.13.0 or newer with `use-proxy-protocol` and `use-forwarded-headers` enabled, its `nginx.conf` defines `$proxy_protocol_addr_trusted` only then (verified with `rke2-ingress-nginx` 1.15.1). It is a name of the template of the controller, check that it still exists after an upgrade of the controller. Without the variable the admission webhook of the controller refuses the ingress and the deployment fails; without the webhook the controller cannot reload its configuration at all.
- `proxy-real-ip-cidr` contains the [Cloudflare ranges](https://www.cloudflare.com/ips/) (and the internal network of the cluster). The ranges are maintained there, not in the deployment (the variable `CLOUDFLARE_IPS` is no longer used).
- snippet annotations are allowed (`allow-snippet-annotations: true`, `annotations-risk-level: Critical`), as the package already required. A controller that drops the snippets leaves the domains unprotected without any error.
- the ports of the controller are reachable through the load balancer only. The controller trusts the address in the PROXY protocol header, whoever can connect to the controller directly can claim a Cloudflare address.

Check the result after the deployment: a request sent directly to the origin has to get 403, e.g. `curl -sk -o /dev/null -w '%{http_code}\n' --resolve www.example.com:443:<origin IP> https://www.example.com/`.

What it means for your project:

- everything that reaches a protected domain outside Cloudflare and outside the trusted ranges gets 403 (e.g. an external monitoring or an integration calling the origin directly)
- the address of the visitor is no longer read from the `CF-Connecting-IP` header by a server-snippet. Such a server-snippet applies to the whole hostname and trusts the header of a request sent directly to the origin, so anybody could pass the IP whitelist and the HTTP auth with a forged address. The deployment does not check the ingresses of your project: when any `Ingress` of the hostname (also one deployed from elsewhere) still contains `real_ip_header CF-Connecting-IP;`, the address can be forged on the whole hostname, remove it from all of them.
- an `Ingress` of your project that publishes other paths of a protected domain has to refuse the direct requests too, its paths stay reachable directly on the origin otherwise. An ingress rendered by `render_ingress` gets the line automatically, add it to the beginning of the `configuration-snippet` of any other one.
- when the domains of one hostname differ in the protection (a path-based domain in `CLOUDFLARE_EXCLUDED_DOMAINS`), the MCP ingress follows the first domain and the redirect hostname (www / non-www) follows one of them, keep the domains of a hostname together
- the RabbitMQ management has its own hostname and whitelist and is not affected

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
