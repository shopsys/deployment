[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Monitor the time to first byte

The deployment generates [Prometheus Operator](https://prometheus-operator.dev/) `Probe` objects that measure the time to first byte (TTFB) of selected pages, and keeps them in step with the configuration.
A project wants it to watch how fast its most important pages respond in the environment `prod`.

| At a glance | |
| --- | --- |
| **You set** | `TTFB_PROBES`, the `source` of `deploy/parts/probes.sh` |
| **Where** | `deploy-project.sh` |
| **Default** | Off |
| **Cluster** | Prometheus Operator, the scrape class `ttfb`, a blackbox exporter and permissions of the deployment account, see Cluster requirements below |

## Setup

Add the probes first, the other tasks (probe another domain, probe a domain with HTTP auth, switch the probes off, remove all probes) are optional.

### Add probes

1. Declare the associative array `TTFB_PROBES` in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`. Its keys are the probe types, its values the paths of the pages:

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
   ```

2. Source the part right before `deploy.sh`, after `kubernetes-variables.sh`:

   ```diff
         source "${DEPLOY_TARGET_PATH}/parts/autoscaling.sh"
   +     source "${DEPLOY_TARGET_PATH}/parts/probes.sh"
         source "${DEPLOY_TARGET_PATH}/parts/deploy.sh"
     }
   ```

The array has to be declared in the function that sources the parts and before `probes.sh` is sourced.
`TTFB_PROBES` changed after the part is sourced stops the deployment, unless the probes are switched off.

The probed URL is `https://<domain><path>`.
The path is appended as it is written, only a missing leading slash is added: an empty path probes `https://<domain>`, `/` probes `https://<domain>/`.
For a domain without a path both are the same HTTP request, so either works and `"/"` is the recommended way to write the homepage.
They differ only when the value of the domain variable contains a path (for example `www.example.com/en`): then `""` probes `https://www.example.com/en` and `"/"` probes `https://www.example.com/en/`.

Write the paths exactly as the pages are served, including the trailing slash.
A probe that is redirected (for example to the path with a trailing slash) measures the redirect as well, or fails, depending on the configuration of the blackbox exporter module.

The probe type may contain only letters and digits, optionally separated by single hyphens (`Homepage`, `Pre-list`), and may be at most 58 characters long.
Types have to be unique regardless of letter case (`Detail` and `detail` would both create `ttfb-detail`).
The type is used unchanged as the `type` label of the metrics.

> [!NOTE]
> Probes are generated only when the environment of the project (the second dash-separated part of `PROJECT_NAME`) is `prod`, for example `myproject-prod`.
> In other environments no probe is generated and the deployment neither checks nor deletes any probe in the cluster.

### Probe another domain

Set `TTFB_PROBES_DOMAIN` to the name of the variable that holds the domain, next to the array.
Set `TTFB_PROBES_PROBER_URL` when the blackbox exporter is not at the address of the probe template:

```diff
      declare -A TTFB_PROBES=(
          ["Homepage"]="/"
      )
+     TTFB_PROBES_DOMAIN=DOMAIN_HOSTNAME_2
+     TTFB_PROBES_PROBER_URL=blackbox-exporter.observability.svc.cluster.local:9115
```

### Probe a domain with HTTP auth

When the domain is behind HTTP auth (`RUNNING_PRODUCTION` is not `1`, or the domain is listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`), set `HTTP_AUTH_CREDENTIALS` in the `username:password` format, see [Restrict access to the domains](access.md).
The deployment URL-encodes the credentials and embeds them into the probe URL.

> [!WARNING]
> The credentials in the probe URL are readable in plain text by anyone who can read the `Probe` objects of the namespace, the configuration and the targets of Prometheus, or the logs and the web interface of the blackbox exporter.
> Prometheus Operator also copies the probe URL into the `instance` label of the measured series, so the credentials are readable to whoever can query Prometheus, unless the scrape class `ttfb` rewrites that label.
> They are also printed to the job log with `DISPLAY_FINAL_CONFIGURATION=1`.

They are in the URL because the `basicAuth` and `authorization` fields of a `Probe` authenticate the request of Prometheus to the blackbox exporter, not the request of the exporter to the page.
The only other way is a blackbox exporter module per project, which is configuration of the cluster.

### Switch the probes off

Set `TTFB_PROBES_ENABLED=0`, in `deploy-project.sh` or as a CI/CD variable.
`TTFB_PROBES` is not read, no probe is generated, and the deployment neither checks nor deletes any probe in the cluster: the probes deployed before stay.

### Remove all probes

Empty or remove `TTFB_PROBES` and deploy: the probes the package created are deleted.
Once the `source` of `deploy/parts/probes.sh` is removed from `deploy-project.sh`, the deployment does not touch the probes at all, so delete them yourself:

```bash
kubectl delete probes.monitoring.coreos.com --namespace=<namespace> --selector=app.kubernetes.io/managed-by=shopsys-deployment,app.kubernetes.io/component=ttfb-probe
```

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `TTFB_PROBES` | Not set | `deploy-project.sh` | The pages to measure, as an associative array of probe types and paths on the domain of `TTFB_PROBES_DOMAIN`. |
| `TTFB_PROBES_DOMAIN` | `DOMAIN_HOSTNAME_1` | Either | The name of the variable with the domain the probes measure. |
| `TTFB_PROBES_ENABLED` | `1` | Either | `0` switches the probes off: none is generated, checked or deleted, and those deployed before stay. |
| `TTFB_PROBES_PROBER_URL` | Not set | Either | The address of the blackbox exporter, written to `spec.prober.url` of every probe instead of the address in the probe template. |

All variables are listed in [Variables](../reference/variables.md).

The entries of `TTFB_PROBES`:

| Key | Default | Description |
| --- | --- | --- |
| `<type>` | Required | The probe type: letters and digits, optionally separated by single hyphens, at most 58 characters, unique regardless of letter case. It is the `type` label of the metrics and names the `Probe` object `ttfb-<lowercased type>`. |
| `<path>` | Required | The path of the page on the domain, written as the page is served, or an empty string for `https://<domain>`. A URL instead of a path skips the probe with a warning. |

## What happens during the deployment

The part generates one `Probe` object per entry from `kubernetes/manifest-templates/probe.template.yaml`.
The deployment sets the name `ttfb-<lowercased type>` (for example `ttfb-pre-list`), the URL, the `project` label (the part of `PROJECT_NAME` before the first dash), the `type` label, the labels `app.kubernetes.io/managed-by: shopsys-deployment`, `app.kubernetes.io/component: ttfb-probe` and `app.kubernetes.io/name: ttfb-<lowercased type>`, and `spec.prober.url` when `TTFB_PROBES_PROBER_URL` is set.
Everything else comes from the template, so override the template in `orchestration/kubernetes/manifest-templates/` when your cluster differs, see [Customize the manifests](customizing-manifests.md).
The job name of every probe is `ttfb`.
The patches of `orchestration/kubernetes/patches/webserver/` cannot change the generated probes: `deploy/parts/kubernetes-variables.sh` applies them before `deploy/parts/probes.sh` adds the probes to the kustomization, so a patch of a probe stops the deployment with `The patches and resources of the project cannot be applied to the kustomization webserver`.

The value of `RUNNING_PRODUCTION` does not affect whether the probes are generated, it only affects HTTP auth.
The probes are applied together with the webserver.
Before the crons are locked, the deployment lists the probes of the namespace and asks the cluster to validate the generated probes and the deletion of the probes that are not configured (dry runs).
A cluster without the `Probe` CRD, a missing permission or a probe refused by the cluster stops the deployment there.
A probe the cluster accepts may still measure nothing: Prometheus Operator leaves out a probe with an unknown scrape class or without the labels Prometheus selects by, and an unknown module fails every measurement.

A probe that cannot be generated is skipped with a warning: an invalid type, a URL instead of a path, a `TTFB_PROBES_DOMAIN` that is not the name of a set variable, HTTP auth without `HTTP_AUTH_CREDENTIALS`, or a missing probe template.
When no probe is generated, a cluster without the `Probe` CRD or a missing permission does not stop the deployment (`[SKIP]`).

After the webserver is applied, the deployment deletes the probes with the labels above that are not configured, so a removed or renamed probe type is cleaned up automatically.
`Probe` objects without these labels (for example created by hand) are never deleted.
When any configured probe is skipped with a warning, nothing is deleted in that deployment, so a configuration mistake does not remove the probes that are already deployed.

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

The log of a deployment with probes:

<!-- tests/scenarios/ttfb-default-domain/expected/output.log -->
```text
Prepare TTFB probes
    [OK] ttfb-category (Category): www.example.com/sample-category
    [OK] ttfb-detail (Detail): www.example.com/sample-product
    [OK] ttfb-homepage (Homepage): www.example.com/
    [OK] ttfb-pre-list (Pre-list): www.example.com/sample-pre-list

...
Check TTFB probes [OK]
...
Deploy new Webserver and PHP-FPM container:
    ...
    Deploy Webserver and PHP-FPM container with Storefront[OK]
    Delete TTFB probes that are no longer configured [OK]
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

The deployment deletes a probe it created when its type is removed, and leaves the other probes:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `probe.monitoring.coreos.com/<name>` | a probe created by other means is not configured in `TTFB_PROBES` | Nothing |
| `probe.monitoring.coreos.com/ttfb-<lowercased-type>` | its type is removed from `TTFB_PROBES`, or `TTFB_PROBES` is emptied or removed, in the environment `prod` | Deletes it |
| `probe.monitoring.coreos.com/ttfb-<lowercased-type>` | its type is removed while another configured probe is skipped with a warning, `TTFB_PROBES_ENABLED=0` is set or `deploy/parts/probes.sh` is not sourced | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

<details>
<summary>Cluster requirements</summary>

Clusters operated by the maintainers of this package meet these requirements.

The cluster needs:

- **Prometheus Operator** with the `Probe` CRD (`monitoring.coreos.com/v1`) that supports the field `spec.scrapeClass`: v0.72.0 or newer, the relabelings of a scrape class are applied to probes since v0.73.0 and its metric relabelings since v0.75.0 (see the [releases](https://github.com/prometheus-operator/prometheus-operator/releases))
- **Prometheus** that selects the `Probe` objects of the namespace of the project: when it selects them by labels (`probeSelector`), add the labels to the probe template
- **The scrape class `ttfb`** defined in the `Prometheus` resource
- **A blackbox exporter** reachable at `prometheus-blackbox-exporter.monitoring.svc.cluster.local:9115`, or at the address set by `TTFB_PROBES_PROBER_URL`, with the module `http_ttfb` in its configuration
- **Permissions of the deployment account** on `probes.monitoring.coreos.com` in the namespace of the project: `get`, `list`, `create`, `patch` and `delete`

To check it:

```bash
kubectl get crd probes.monitoring.coreos.com
kubectl get prometheus --all-namespaces -o yaml
kubectl auth can-i list probes.monitoring.coreos.com --namespace=<namespace>
kubectl auth can-i delete probes.monitoring.coreos.com --namespace=<namespace>
```

</details>

<details>
<summary>Take over probes that already exist</summary>

This applies when the pages are already measured by `Probe` objects created by other means (by hand, from a repository of the infrastructure).
The deployment takes them over, so the metrics continue in the same series and no page is measured twice.

An existing probe is taken over when it is in the namespace of the project and its name equals the name of a generated probe (`ttfb-<lowercased type>`).
The generated probe is applied over it by `kubectl apply`: the fields of the template and the labels of the package are set, the fields the template does not have stay.
The exception is a probe that was itself created by `kubectl apply`: it loses what its last `kubectl apply` set and the generated probe does not have.
The check reports it: a lost label of the object is a warning (Prometheus may select the probes by it), a lost label of the target or lost relabelings would change the series and stop the deployment, so add such fields to the probe template.
A probe named otherwise cannot be taken over, it is left untouched, as is every existing probe created by other means that is not configured in `TTFB_PROBES`.

1. Read the existing probes:

   ```bash
   kubectl get probes.monitoring.coreos.com --namespace=<namespace> -o yaml
   ```

2. Configure `TTFB_PROBES` after them, so the series keep their labels: the types as they are in the `type` label of the existing probes including the letter case (`Pre-list` for `ttfb-pre-list` with `type: Pre-list`), the domain they probe and the paths as they are in their URLs (an empty path for `https://<domain>`, `/` for `https://<domain>/`). The job name (`ttfb`) and the `project` label have to match what the package generates. Where Prometheus keeps the URL in the `instance` label, a changed URL starts new series as well.
3. If the probes are managed by another tool (Helm, Argo CD, Flux), make it give them up without deleting them first (`helm.sh/resource-policy: keep`, `Prune=false`, `prune: disabled`), otherwise it deletes or reverts them. Probes created by hand need nothing.
4. Deploy. The check before the crons are locked prints what happens to the probes of the namespace:

   <!-- tests/scenarios/ttfb-takeover/expected/output.log -->
   ```text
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

   <!-- tests/scenarios/ttfb-takeover-changes-series/expected/output.log -->
   ```text
   Check TTFB probes [ERROR]

       ttfb-homepage is in the namespace already and was not created by this package, it is taken over
       [ERROR] ttfb-detail would change from "job ttfb, project myproject, type detail" to "job ttfb, project myproject, type Detail" and its metrics would start as new series. Write its type in TTFB_PROBES as the existing probe has it to keep its series, or delete ttfb-detail from the cluster to start new ones
   ```

   A warning does not stop the deployment, an error does. The other lines are informational, nothing is printed about a probe that stays as it is. The check does not print the credentials of a URL.

5. Check the result, and that the series continue in Prometheus (`probe_success{job="ttfb"}`):

   ```bash
   kubectl get probes.monitoring.coreos.com --namespace=<namespace> --show-labels
   ```

A probe that was taken over belongs to the package from then on: the deployment deletes it once its type is removed from `TTFB_PROBES`.

</details>

## Related pages

- [Restrict access to the domains](access.md): HTTP auth of the probed domain
- [Customize the manifests](customizing-manifests.md): overriding the probe template
- [Add and remove domains](domains.md): the domain variables `TTFB_PROBES_DOMAIN` points at
- [Structure of deploy-project.sh](../getting-started/deploy-project.md): the order of the parts
