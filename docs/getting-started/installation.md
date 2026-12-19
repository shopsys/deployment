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

1. Copy [`deploy-project.sh`](https://github.com/shopsys/shopsys/blob/96b0fe73d77a4ae1472592de15544043ae392d7b/project-base/app/deploy/deploy-project.sh) of project-base to `deploy/deploy-project.sh`. Its parts are described in [Structure of deploy-project.sh](deploy-project.md).
2. Create the htpasswd file with the login credentials of the HTTP auth at `deploy/basicHttpAuth`, or copy [`basicHttpAuth`](https://github.com/shopsys/project-base/blob/HEAD/app/deploy/basicHttpAuth) of project-base. The login of the copied file is `username/password`, see [Restrict access to the domains](../guides/access.md) to change it.
3. Copy [`nginx.yaml`](https://github.com/shopsys/project-base/blob/HEAD/app/orchestration/kubernetes/configmap/nginx.yaml) of project-base to `orchestration/kubernetes/configmap/nginx.yaml`. The deployment stops when the file is missing, the webserver kustomization cannot be built without it.

## Set up GitLab CI

1. Add the stage `deploy` to `.gitlab-ci.yml`.

   ```diff
     stages:
         - build
         - test
         - review
   +     - deploy
         - service
   ```

2. Add the template of the deploy job.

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

3. Add the jobs that deploy the production and the devel environment. `KUBE_PROD` and `KUBE_DEV` are CI/CD variables with the kubeconfig of each cluster.

   ```yaml
   deploy:production:
       <<: *deploy
       resource_group: deploy_production
       variables:
           KUBE_CONFIG: ${KUBE_PROD}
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
           KUBE_CONFIG: ${KUBE_DEV}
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

## Set the CI/CD variables

Set the variables in GitLab, Settings > CI/CD > Variables.
Variables that differ between environments (`PROJECT_NAME`, `RUNNING_PRODUCTION`, `FIRST_DEPLOY` and the domains) are set for each environment.

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CI_REGISTRY` | Required | CI/CD variable | The registry server of the secret `dockerregistry` the pods pull the images with. |
| `CONFIG_DIRECTORY` | `config` | Either | The directory of `domains_urls.yaml.dist` (or `.yml.dist`), relative to the application root. |
| `DEPLOY_REGISTER_PASSWORD` | Required | CI/CD variable | The password of `DEPLOY_REGISTER_USER`. |
| `DEPLOY_REGISTER_USER` | Required | CI/CD variable | The user the deployment creates the secret `dockerregistry` for `CI_REGISTRY` with, the pods pull the images with the secret. |
| `DISPLAY_FINAL_CONFIGURATION` | Required | CI/CD variable | `1` prints the built manifests of the migration job and of the webserver to the job log, `0` does not. |
| `DOMAIN_HOSTNAME_<number>` | Required | CI/CD variable | The hostname of a domain, optionally followed by a path (`www.example.com/en`), without `https://`. |
| `FIRST_DEPLOY` | Required | CI/CD variable | `1` runs the migration job of the first deployment of an environment (`phing cluster-first-deploy`), `0` the migration job of every later deployment. |
| `FIRST_DEPLOY_LOAD_DEMO_DATA` | `0` | CI/CD variable | `1` loads the demo data in the first deployment, together with `FIRST_DEPLOY=1`. |
| `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` | Not set | CI/CD variable | The JSON key of the service account of the secret `dockerregistry` with `GCLOUD_DEPLOY=true`. |
| `GCLOUD_CONTAINER_REGISTRY_EMAIL` | Not set | CI/CD variable | The email of the secret `dockerregistry` with `GCLOUD_DEPLOY=true`. |
| `GCLOUD_DEPLOY` | Not set | CI/CD variable | `true` creates the secret `dockerregistry` for `eu.gcr.io` from `GCLOUD_CONTAINER_REGISTRY_ACCOUNT` instead of `DEPLOY_REGISTER_USER`. |
| `KUBE_CONFIG` | Required | CI/CD variable | The kubeconfig of the deployment account, written to `/root/.kube/config` by the deploy job of `.gitlab-ci.yml`. |
| `PROJECT_NAME` | Required | CI/CD variable | The namespace of the environment, `<project>-<environment>` (`myproject-prod`): the part before the first dash is the project, the second dash-separated part the environment. |
| `RABBITMQ_DEFAULT_PASS` | Required | CI/CD variable | The password of `RABBITMQ_DEFAULT_USER`, written to the `{{RABBITMQ_DEFAULT_PASS}}` placeholder when it is listed in `VARS`. |
| `RABBITMQ_DEFAULT_USER` | Required | CI/CD variable | The user of RabbitMQ and its management, written to the `{{RABBITMQ_DEFAULT_USER}}` placeholder when it is listed in `VARS`. |
| `RUNNING_PRODUCTION` | Required | CI/CD variable | `1` for a production environment, whose domains have no HTTP auth unless listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`. |
| `S3_ENDPOINT` | Required | CI/CD variable | The address of the S3 storage, written to the `{{S3_ENDPOINT}}` placeholders of the manifests. |
| `STOREFRONT_TAG` | Required | CI/CD variable | The image of the Storefront, written to the `{{STOREFRONT_TAG}}` placeholder when it is listed in `VARS`. |
| `TAG` | Required | CI/CD variable | The image of the application (PHP-FPM, cron, the consumers and the migration job), written to the `{{TAG}}` placeholders when it is listed in `VARS`. |

All variables are listed in [Variables](../reference/variables.md).

- **Credentials of the registry**: generate them in GitLab, Settings > Repository > Deploy Tokens, with the `read_registry` scope only.
- **Variables of the project**: the CI/CD variables of the database, the search, the storage, the mailer and the messenger are read by `deploy-project.sh`, not by the package, see [Variables read by deploy-project.sh of the project](../reference/variables.md#variables-read-by-deploy-projectsh-of-the-project).
- **Your own variables**: add them to `deploy-project.sh`, see [Pass environment variables to the containers](../guides/environment-variables.md).

> [!NOTE]
> `DISPLAY_FINAL_CONFIGURATION=1` prints the values of the environment variables of the containers to the job log.

## Deploy for the first time

1. Set `FIRST_DEPLOY=1` for the environment. Set `FIRST_DEPLOY_LOAD_DEMO_DATA=1` too when the environment should get the demo data.
2. Run the deploy job of the environment. The deployment creates the namespace and the secrets, generates the keys of the FE API once and runs the migration job of the first deployment.
3. Set `FIRST_DEPLOY=0` for the environment, every later deployment runs the migration job of a continuous deployment.

Every check of the deployment and how it ends is listed in [Deployment checks](../reference/deployment-checks.md).

<details>
<summary>Cluster requirements</summary>

Clusters operated by the maintainers of this package meet these requirements.

The cluster needs:

- **Ingress controller of the class `nginx`** (ingress-nginx), which accepts the annotation `nginx.ingress.kubernetes.io/configuration-snippet` that the ingresses of the package set
- **cert-manager** with a `ClusterIssuer` named `letsencrypt-prod`, which the ingresses of the domains refer to
- **Storage class `nfs-client`** for the volume of RabbitMQ, unless RabbitMQ is switched off
- **Permissions of the deployment account** to create the namespace, to create, get and delete secrets, to apply the resources of the namespace, to delete pods, jobs and autoscalers, to read the logs of pods and to run commands in them

To check it:

```bash
kubectl get ingressclass nginx
kubectl get clusterissuer letsencrypt-prod
kubectl get storageclass nfs-client
kubectl auth can-i create namespaces
kubectl auth can-i create secrets --namespace=<project>-<environment>
kubectl auth can-i create pods/exec --namespace=<project>-<environment>
```

</details>

## Related pages

- [Structure of deploy-project.sh](deploy-project.md): the file you copied
- [Restrict access to the domains](../guides/access.md): change the HTTP auth credentials
- [Add and remove domains](../guides/domains.md): fill in the domains
- [Variables](../reference/variables.md): every variable in one place
