[Documentation](../../README.md#documentation) / [Getting started](../../README.md#getting-started)

# Installation

This page installs the package into a project, sets up the GitLab CI job that runs it and deploys the project for the first time.
Every path is relative to the application root (`app/` in project-base).

## Install the package

1. Install the package with Composer.

   ```bash
   composer require shopsys/deployment
   ```

## Add the files of the project

1. Copy [`deploy-project.sh`](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/deploy/deploy-project.sh) of project-base to `deploy/deploy-project.sh`. Its parts are described in [Structure of deploy-project.sh](deploy-project.md).
2. Create the htpasswd file with the login credentials of the HTTP auth at `deploy/basicHttpAuth`, or copy [`basicHttpAuth`](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/deploy/basicHttpAuth) of project-base. The login of the copied file is `shopsys/shopsys`, see [Restrict access to the domains](../guides/access.md) to change it.
3. Copy [`nginx.yaml`](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/orchestration/kubernetes/configmap/nginx.yaml) of project-base to `orchestration/kubernetes/configmap/nginx.yaml`. The deployment stops when the file is missing, the webserver kustomization cannot be built without it.
4. Run the merge in the build of the image of the application, after `composer install`: add `RUN chmod +x ./deploy/deploy-project.sh && ./deploy/deploy-project.sh merge` to the `Dockerfile` of PHP-FPM, as the [`Dockerfile` of project-base](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/docker/php-fpm/Dockerfile) does. The merge writes its result to `var/deployment/`, which the deploy job copies out of the image.

## Set up GitLab CI

The excerpts below are the parts of the [`.gitlab-ci.yml` of project-base](https://github.com/shopsys/shopsys/blob/HEAD/project-base/.gitlab-ci.yml) that the deployment needs.
Its jobs `build` and `build-storefront` build and push the images of the application and of the Storefront.

1. Add the stage `deploy` to `.gitlab-ci.yml`.

   ```diff
     stages:
         - build
         - test
         - review
   +     - deploy
         - service
   ```

2. Define the images the build jobs push and log in to the registry before every job, in the global `variables` and `before_script`. `TAG` and `STOREFRONT_TAG` are what the deployment deploys.

   ```yaml
   variables:
       TAG: ${CI_REGISTRY_IMAGE}/${CI_COMMIT_REF_SLUG}:${CI_COMMIT_SHA}-${CI_PIPELINE_ID}
       STOREFRONT_TAG: ${CI_REGISTRY_IMAGE}/${CI_COMMIT_REF_SLUG}:${CI_COMMIT_SHA}-${CI_PIPELINE_ID}-storefront

   before_script:
       - echo ${CI_REGISTRY_PASSWORD} | docker login -u ${CI_REGISTRY_USER} ${CI_REGISTRY} --password-stdin
   ```

3. Add the template of the deploy job. The job needs the images of the build jobs, and it changes into the application root (`app/` in project-base, leave `cd ./app/` out when the application root is the root of the repository), because the deployment finds `CONFIG_DIRECTORY` relative to the current directory.

   ```yaml
   .deploy: &deploy
       image:
           name: shopsys/kubernetes-buildpack:2.0
       stage: deploy
       needs:
           - build
           - build-storefront
       tags:
           - docker
       rules:
           -   if: '$CI_PIPELINE_SOURCE == "schedule"'
               when: never
       script:
           - cd ./app/
           - docker create -ti --name image ${TAG} bash
           - docker cp image:/var/www/html/var/ ./
           - mkdir -p /root/.kube/ && echo "${KUBE_CONFIG}" > /root/.kube/config
           - chmod +x ./deploy/deploy-project.sh && ./deploy/deploy-project.sh deploy
   ```

4. Add the jobs that deploy the production and the devel environment. `KUBE_PROD` and `KUBE_DEV` are CI/CD variables with the kubeconfig of each cluster.

   ```yaml
   deploy:production:
       <<: *deploy
       resource_group: deploy_production
       variables:
           KUBE_CONFIG: ${KUBE_PROD}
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
           KUBE_CONFIG: ${KUBE_DEV}
       rules:
           -   if: '$CI_PIPELINE_SOURCE == "schedule"'
               when: never
           -   if: '$CI_COMMIT_BRANCH == "devel" || $CI_COMMIT_BRANCH =~ /^devel-.*$/'
       environment:
           name: devel
           url: https://${DOMAIN_HOSTNAME_1}
   ```

## Set the CI/CD variables

Set the variables in GitLab, Settings > CI/CD > Variables.
Set the variables that differ between environments for each environment: `PROJECT_NAME`, `RUNNING_PRODUCTION`, `FIRST_DEPLOY`, the domains, the address and the password of the database and the kubeconfig (`KUBE_PROD` and `KUBE_DEV`), and `RABBITMQ_DOMAIN_HOSTNAME`, `USING_CLOUDFLARE`, `MCP_INGRESS_ENABLED`, `MCP_IP_WHITELIST` and `ENABLE_CONSUMER_AUTOSCALING` when you use them.
The other variables can be set once for all environments.
You do not create the rows with `.gitlab-ci.yml`, which [Set up GitLab CI](#set-up-gitlab-ci) defines, and the rows predefined by GitLab, which GitLab sets in every job.

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CI_REGISTRY` | Required | Predefined by GitLab | The registry server of the secret `dockerregistry` the pods pull the images with. |
| `CONFIG_DIRECTORY` | `config` | Either | The directory of `domains_urls.yaml.dist` (or `.yml.dist`), relative to the application root. |
| `DEPLOY_REGISTER_PASSWORD` | Required | CI/CD variable | The password of `DEPLOY_REGISTER_USER`. |
| `DEPLOY_REGISTER_USER` | Required | CI/CD variable | The user the deployment creates the secret `dockerregistry` for `CI_REGISTRY` with, the pods pull the images with the secret. |
| `DISPLAY_FINAL_CONFIGURATION` | Required | CI/CD variable | `1` prints the built manifests of the migration job and of the webserver to the job log, `0` does not. |
| `FIRST_DEPLOY` | `0` | CI/CD variable | `1` runs the migration job of the first deployment (`phing cluster-first-deploy`), which drops all tables of the database, instead of that of a continuous deployment. |
| `FIRST_DEPLOY_LOAD_DEMO_DATA` | `0` | CI/CD variable | `1` loads the demo data in the first deployment, together with `FIRST_DEPLOY=1`. |
| `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` | Not set | CI/CD variable | The JSON key of the service account of the secret `dockerregistry` with `GCLOUD_DEPLOY=1`. |
| `GCLOUD_CONTAINER_REGISTRY_EMAIL` | Not set | CI/CD variable | The email of the secret `dockerregistry` with `GCLOUD_DEPLOY=1`. |
| `GCLOUD_DEPLOY` | `0` | CI/CD variable | `1` creates the secret `dockerregistry` for `eu.gcr.io` from `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` instead of `DEPLOY_REGISTER_USER`. |
| `KUBE_CONFIG` | Required | `.gitlab-ci.yml` | The kubeconfig of the deployment account, written to `/root/.kube/config` by the deploy job of `.gitlab-ci.yml`. |
| `PROJECT_NAME` | Required | CI/CD variable | The namespace of the environment, `<project>-<environment>` (`myproject-prod`): the part before the first dash is the project, the second dash-separated part the environment, which differs between production and devel. |
| `RUNNING_PRODUCTION` | Required | CI/CD variable | `1` for a production environment, whose domains have no HTTP auth unless listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`. |
| `S3_ENDPOINT` | Required | CI/CD variable | The address of the S3 storage, written to the `{{S3_ENDPOINT}}` placeholders of the manifests. |
| `STOREFRONT_TAG` | Required | `.gitlab-ci.yml` | The image of the Storefront, written to the `{{STOREFRONT_TAG}}` placeholder when it is listed in `VARS`. |
| `TAG` | Required | `.gitlab-ci.yml` | The image of the application (PHP-FPM, cron, the consumers and the migration job), written to the `{{TAG}}` placeholders when it is listed in `VARS`. |

All variables are listed in [Variables](../reference/variables.md).

- **Domains**: `DOMAIN_HOSTNAME_1` and the variables of the other domains are required, see [Add and remove domains](../guides/domains.md).
- **RabbitMQ**: `RABBITMQ_DEFAULT_USER`, `RABBITMQ_DEFAULT_PASS` and `RABBITMQ_IP_WHITELIST` are required while they are listed in `VARS`, which is what you do when RabbitMQ is switched on, see [Configure the components](../guides/components.md).
- **Credentials of the registry**: generate them in GitLab, Settings > Repository > Deploy Tokens, with the `read_registry` scope only.
- **Variables of the project**: the CI/CD variables of the database, the search, the storage, the mailer and the messenger are read by `deploy-project.sh`, not by the package, see [Variables read by deploy-project.sh of the project](../reference/variables.md#variables-read-by-deploy-projectsh-of-the-project).
- **Your own variables**: add them to `deploy-project.sh`, see [Pass environment variables to the containers](../guides/environment-variables.md).

> [!NOTE]
> `DISPLAY_FINAL_CONFIGURATION=1` prints the values of the environment variables of the containers to the job log.

## Deploy for the first time

The first deployment of an environment runs the Phing target `cluster-first-deploy` instead of the migrations of a continuous deployment, and `FIRST_DEPLOY=1` asks for it.
The target starts by dropping all tables of the database, see [`build.xml`](https://github.com/shopsys/shopsys/blob/HEAD/packages/framework/build.xml) of the framework, so the deployment stops when `FIRST_DEPLOY=1` is set together with `RUNNING_PRODUCTION=1`.
Set `FIRST_DEPLOY_LOAD_DEMO_DATA=1` too when the environment should get the demo data.

### Deploy a new production environment

1. Set `RUNNING_PRODUCTION=0` and `FIRST_DEPLOY=1` for the environment.
2. Run the deploy job of the environment. The deployment creates the namespace and the secrets, generates the keys of the FE API once and runs the migration job of the first deployment.
3. Set `RUNNING_PRODUCTION=1` and `FIRST_DEPLOY=0`.
4. Run the deploy job again, before you open the shop.

> [!WARNING]
> If both variables are left unchanged after step 2, the next deployment drops all tables of the database again.

Until the second deployment the environment runs with `RUNNING_PRODUCTION=0`:

- **HTTP auth**: every domain has it.
- **Mail**: `MAILER_FORCE_WHITELIST` is `true`, so mail goes only to the whitelisted addresses.
- **Resources**: the resource requests are lowered and the autoscalers keep 2 replicas.

The second deployment raises the resource requests (unless `DOWNSCALE_RESOURCE=1`), which restarts Redis and RabbitMQ, and the data in Redis, such as sessions and cache, are lost.

### Deploy any other environment

1. Set `FIRST_DEPLOY=1` for the environment, which has `RUNNING_PRODUCTION=0`.
2. Run the deploy job of the environment.
3. Set `FIRST_DEPLOY=0`, otherwise every later deployment drops all tables of the database.

Every check of the deployment and how it ends is listed in [Deployment checks](../reference/deployment-checks.md).

<details>
<summary>Cluster requirements</summary>

Clusters operated by the maintainers of this package meet these requirements.

The cluster needs:

- **Ingress controller of the class `nginx`** (ingress-nginx), which accepts the annotation `nginx.ingress.kubernetes.io/configuration-snippet` that the ingresses of the package set
- **cert-manager** with a `ClusterIssuer` named `letsencrypt-prod`, which the ingresses of the domains refer to
- **Storage class `nfs-client`** for the volume of RabbitMQ, unless RabbitMQ is switched off
- **Permissions of the deployment account** to create the namespace, to create, get and delete secrets, to apply the resources of the namespace (create, get and patch them), to list and get pods, to read their logs and to run commands in them, to get and watch deployments, to get jobs and to delete pods, jobs and autoscalers; the features add their own, see [Autoscale PHP-FPM and the Storefront](../guides/autoscaling.md), [Declare consumers](../guides/consumers.md), [Autoscale consumers by queue backlog](../guides/consumer-autoscaling.md) and [Monitor the time to first byte](../guides/ttfb-monitoring.md)

To check it:

```bash
kubectl get ingressclass nginx
kubectl get clusterissuer letsencrypt-prod
kubectl get storageclass nfs-client
kubectl auth can-i create namespaces
kubectl auth can-i create secrets --namespace=<project>-<environment>
kubectl auth can-i create pods/exec --namespace=<project>-<environment>
kubectl auth can-i list pods --namespace=<project>-<environment>
kubectl auth can-i delete jobs --namespace=<project>-<environment>
```

</details>

## Related pages

- [Structure of deploy-project.sh](deploy-project.md): the file you copied
- [Restrict access to the domains](../guides/access.md): change the HTTP auth credentials
- [Add and remove domains](../guides/domains.md): fill in the domains
- [Variables](../reference/variables.md): every variable in one place
