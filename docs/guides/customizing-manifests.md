[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Customize the manifests

A project changes the Kubernetes manifests of the package by patches, adds manifests of its own or replaces a manifest of the package as a whole.
A project wants a patch for a few changed fields (an init container, a volume, resources of a container), because it keeps the later changes of the package (an image upgraded because of a vulnerability, a new volume, a new resource).

| At a glance | |
| --- | --- |
| **You set** | Files in `orchestration/kubernetes/patches/<target>/` and `orchestration/kubernetes/resources/<target>/`, or a copy of a manifest of the package |
| **Where** | Files of the project, in `orchestration/kubernetes/` |
| **Default** | The manifests of the package are deployed unchanged |
| **Cluster** | Nothing extra |

## Setup

Patch a manifest, add a resource or override a manifest.

### Patch a manifest

The manifests of the package are built by kustomizations.
The directory of a patch or a resource is named after the kustomization (the target) the manifest belongs to:

| Target | Kustomization | Contains |
| --- | --- | --- |
| `webserver` | `kustomize/webserver` | PHP-FPM with the webserver, the Storefront and the ingresses |
| `cron` | `kustomize/cron` | cron, deployed after the application is migrated |
| `migrate-application/continuous-deploy` | `kustomize/migrate-application/continuous-deploy` | Redis, RabbitMQ, Gotenberg, the consumers and the migration job, deployed before the migrations |
| `migrate-application/first-deploy` | `kustomize/migrate-application/first-deploy` | the same for the first deployment (`FIRST_DEPLOY=1`) |
| `migrate-application/first-deploy-with-demo-data` | `kustomize/migrate-application/first-deploy-with-demo-data` | the same for the first deployment with demo data (`FIRST_DEPLOY_LOAD_DEMO_DATA=1`) |
| `migrate-application` | all three `migrate-application` kustomizations | |

Manifests in these directories are added to the kustomizations of the package, you do not override any `kustomization.yaml`.

A patch is a [strategic merge patch](https://kubectl.docs.kubernetes.io/references/kustomize/kustomization/patches/).
It contains only the fields it changes and names the patched resource by its `apiVersion`, `kind` and `metadata.name`.

1. Create the patch in the directory of its target.
   The example adds an init container that generates the error pages of the application before it starts to the PHP-FPM pod:

   ```yaml
   # orchestration/kubernetes/patches/webserver/grunt-init-container.yaml
   apiVersion: apps/v1
   kind: Deployment
   metadata:
       name: webserver-php-fpm
   spec:
       template:
           spec:
               volumes:
                   -   name: error-pages
                       emptyDir: {}
               initContainers:
                   -   name: copy-source-codes-to-volume
                   -   name: grunt
                       image: "{{TAG}}"
                       workingDir: /var/www/html
                       command: ["sh", "-c", "./phing grunt error-pages-generate"]
                       volumeMounts:
                           -   name: error-pages
                               mountPath: /var/www/html/var/errorPages
                           -   name: domains-urls
                               mountPath: /var/www/html/{{DOMAINS_URLS_FILEPATH}}
                               subPath: "{{DOMAINS_URLS_FILENAME}}"
               containers:
                   -   name: php-fpm
                       volumeMounts:
                           -   name: error-pages
                               mountPath: /var/www/html/var/errorPages
   ```

   PHP-FPM runs the application from its image and shares only the `web` directory with nginx through the volume `source-codes`.
   What an init container prepares for PHP elsewhere needs a volume of its own mounted in both, as the example does.

2. Run the deployment.
   The patch is applied when the manifests are built, so it also overrides the values the deployment sets (for example the CPU requests it lowers outside production).

A patch merges the lists of named items (containers, init containers, volumes, environment variables) by their `name` and the volume mounts by their `mountPath`.
An item with a new key is added, the fields of an item with an existing key are changed and the other items stay as they are.
Other lists, such as `command` or `args`, are replaced.

The next patch changes the webserver container and adds a volume, it mounts the `ConfigMap` that [Add a resource](#add-a-resource) creates:

```yaml
# orchestration/kubernetes/patches/webserver/robots-txt.yaml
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

> [!NOTE]
> A patch moves the items of a list it mentions to the beginning of the list, in the order of the patch.
> It matters for init containers, which run one by one in this order, and for containers: the deployment runs its commands (`kubectl exec`) in the first container of the PHP-FPM and cron pods.
> List the items that have to stay in front by their name only, as `copy-source-codes-to-volume` and `php-fpm` in the examples above.

- Files with the extension `.yaml` or `.yml` are added in alphabetical order, the files placed directly in `migrate-application/` before the files of its subdirectories, so a patch of one `migrate-application` kustomization is applied after a patch of all three.
- Files and directories starting with a dot are ignored.
- Only strategic merge patches are supported.
  A JSON patch (RFC 6902) needs a `target` in the kustomization, put it into an overridden `kustomization.yaml`.
- A container you add by a patch gets the environment variables of the project when you list it in `deploy-project.sh`, see [Pass environment variables to the containers](environment-variables.md).

### Add a resource

An additional resource is deployed together with the target.
The kustomization sets the namespace of the environment, so the manifest does not name it.

1. Create the manifest in the directory of its target, see the targets in [Patch a manifest](#patch-a-manifest).
   The example is the `ConfigMap` mounted by the patch above:

   ```yaml
   # orchestration/kubernetes/resources/webserver/configmap-robots-txt.yaml
   apiVersion: v1
   kind: ConfigMap
   metadata:
       name: robots-txt
   data:
       robots.txt: |
           User-agent: *
           Disallow: /
   ```

2. Run the deployment.

The placeholders of the variables listed in `VARS` are replaced in patches and resources as well: those the project lists (`TAG` and `PROJECT_NAME` in project-base) and those `deploy/parts/kubernetes-variables.sh` adds (`NGINX_VERSION`, `REDIS_VERSION`, `REDIS_EXPORTER_VERSION`, `RABBITMQ_VERSION`, `GOTENBERG_VERSION`, `ADMIN_URL`, `NAME_OF_PROJECT`, `PROJECT_ENVIRONMENT`, `DOMAINS_URLS_FILEPATH`, `DOMAINS_URLS_FILENAME` and `S3_ENDPOINT`).
A placeholder of a variable that is not listed stays as it is.

### Override a manifest

An overridden manifest replaces the manifest of the package as a whole, so it does not get the later changes of the package.
Use it only for what a patch cannot express.

1. Copy the manifest from the package to the same path under `orchestration/kubernetes/`:

   ```bash
   mkdir -p orchestration/kubernetes/configmap
   cp vendor/shopsys/deployment/kubernetes/configmap/nginx.yaml orchestration/kubernetes/configmap/nginx.yaml
   ```

2. Edit the copy.

The deployment copies `kubernetes/` of the package and then `orchestration/kubernetes/` of the project over it, so the same path means the same file.
It works the same way for the templates in `manifest-templates/` (the consumers, their autoscalers and the probes) and for a `kustomization.yaml`: the patches and resources of the project are added to an overridden one as well.

## What happens during the deployment

The manifests are added to the kustomizations when `deploy/parts/kubernetes-variables.sh` is sourced.
The placeholders are replaced in them and the changed kustomizations are built right away, so an unknown directory, a patch of a resource that does not exist or an invalid manifest stops the deployment before anything is deployed.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A directory in `patches/` or `resources/` is not named after a kustomization | Preparation | Stops | `Directory orchestration/kubernetes/<patches-or-resources>/<directory> is not named after a kustomization, use one of: <kustomizations>` |
| A file in `patches/` or `resources/` is not a `.yaml` or `.yml` manifest | Preparation | Stops | `File orchestration/kubernetes/<patches-or-resources>/<path> is not a .yaml or .yml manifest (files and directories starting with a dot are ignored)` |
| A file in `patches/` or `resources/` is outside a directory | Preparation | Stops | `File orchestration/kubernetes/<patches-or-resources>/<file> has to be placed into a directory named after a kustomization: <kustomizations>` |
| A kustomization with patches or resources of the project cannot be built | Preparation | Stops | `The patches and resources of the project cannot be applied to the kustomization <kustomization>:` |
| A patch changes the first container of the PHP-FPM or cron pod | Preparation | Stops | `The patches of the project make "<container>" the first container of the <deployment> deployment instead of "<container>", which the deployment runs its commands in.` |
| A kustomization that is deployed cannot be built | Validation | Stops | `The kustomization <kustomization> cannot be built:` |

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

The deployment never deletes a resource of a manifest you removed from `orchestration/kubernetes/`, it stays in the namespace:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `<resource>/<name>` of a manifest of the project | the manifest is removed from `orchestration/kubernetes/` or from its kustomization | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<details>
<summary>Patch resources of a switched off component</summary>

A patch of resources that are not deployed (those of a switched off component, or the RabbitMQ management `Ingress` when it is not published) is not applied, because kustomize would fail on it.
The deployment lists the patch in the log:

<!-- tests/scenarios/without-rabbitmq-and-gotenberg/expected/output.log -->
```text
Prepare Kubernetes variables [OK]
    orchestration/kubernetes/patches/migrate-application/rabbitmq-storage.yaml is not applied, it patches resources that are not deployed: StatefulSet/rabbitmq
```

A file that patches such a resource together with other resources stops the deployment, split it into a file for each.
The checks of these patches are listed in the group [Configure the components](../reference/deployment-checks.md#configure-the-components) of [Deployment checks](../reference/deployment-checks.md).

</details>

## Related pages

- [Pass environment variables to the containers](environment-variables.md): give the variables to a container added by a patch
- [Configure the components](components.md): switch off the Storefront, RabbitMQ or Gotenberg
- [Deployment checks](../reference/deployment-checks.md): the checks of patches and resources
- [Resources that are no longer deployed](../reference/leftover-resources.md): what stays in the namespace
