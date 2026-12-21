[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Add and remove domains

The deployment publishes the project on every domain listed in `DOMAINS`, each with its own ingress and TLS certificate.
A project adds a domain for another language or country, removes one it stops serving, and can keep some domains behind HTTP auth while it launches the others.

| At a glance | |
| --- | --- |
| **You set** | `DOMAINS`, `DOMAIN_HOSTNAME_<number>`, `FORCE_HTTP_AUTH_IN_PRODUCTION` |
| **Where** | `deploy-project.sh`, CI/CD variable |
| **Default** | The domains listed in `DOMAINS`, with HTTP auth on every domain unless `RUNNING_PRODUCTION=1` |
| **Cluster** | Nothing extra |

## Setup

Add a domain, remove a domain or launch only some of the domains.

### Add a domain

The example adds a third domain to a project with two:

| CI/CD variable | Hostname |
| --- | --- |
| `DOMAIN_HOSTNAME_1` | `www.example.com` |
| `DOMAIN_HOSTNAME_2` | `www.example.net` |
| `DOMAIN_HOSTNAME_3` | `www.example.org` |

1. Create the CI/CD variable `DOMAIN_HOSTNAME_3` with the hostname of the domain, optionally followed by a path (`www.example.com/en`), without `https://`.
2. Add the name of the variable to `DOMAINS` in the `deploy()` function of `deploy-project.sh`:

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
             DOMAIN_HOSTNAME_2
   +         DOMAIN_HOSTNAME_3
         )
   ```

### Remove a domain

1. Remove the name of the variable from `DOMAINS` in the `deploy()` function of `deploy-project.sh`:

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
             DOMAIN_HOSTNAME_2
   -         DOMAIN_HOSTNAME_3
         )
   ```

2. Remove the domain from the domain configuration of the application as well, starting with its entry in `domains_urls.yaml.dist` in `CONFIG_DIRECTORY`. The deployment writes the URL of the n-th entry of `DOMAINS` to the n-th entry of that file, so without the change of the application the URLs shift onto other domains of the application.
3. Delete the CI/CD variable of the domain when no other part of the project reads it.
4. After the deployment, list the ingresses of the environment and delete the one of the removed domain, the deployment does not delete it:

   ```bash
   kubectl get ingress --namespace=myproject-prod
   kubectl delete ingress eshop-domain-<index> --namespace=myproject-prod
   ```

The ingresses are numbered from `0` in the order of `DOMAINS`.
The ingress with the highest number of the former list is not applied by the deployment, the ingresses with lower numbers are applied for the domains at those positions.

### Launch only some domains

A production environment has no HTTP auth on its domains.
To launch the domains one by one, list the domains that stay behind HTTP auth in the array `FORCE_HTTP_AUTH_IN_PRODUCTION`, declared right after `DOMAINS` in the `deploy()` function of `deploy-project.sh`:

```diff
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
          DOMAIN_HOSTNAME_2
      )

+     FORCE_HTTP_AUTH_IN_PRODUCTION=(
+         DOMAIN_HOSTNAME_2
+     )

      ...
```

Remove the name from the array to launch the domain.
The array has no effect with `RUNNING_PRODUCTION=0`, every domain has HTTP auth then.
The credentials and the addresses that skip the HTTP auth are described in [Restrict access to the domains](access.md).

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DISABLE_WEBSITE_RUNNING_CHECK` | `false` | Either | Any value other than `false` skips the check of the websites at the end of the deployment. |
| `DOMAIN_HOSTNAME_<number>` | Required | CI/CD variable | The hostname of a domain, optionally followed by a path (`www.example.com/en`), without `https://`. |
| `DOMAINS` | Required | `deploy-project.sh` | The names of the variables with the hostnames of the domains, one ingress per domain. |
| `FORCE_HTTP_AUTH_IN_PRODUCTION` | Not set | `deploy-project.sh` | The names of the variables of the domains that keep the HTTP auth with `RUNNING_PRODUCTION=1`. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The deployment prepares one ingress for every entry of `DOMAINS` and checks every domain when it finishes.
The ingresses need the ingress controller and the certificate issuer every installation needs, see [Installation](../getting-started/installation.md).

- **Ingress**: `eshop-domain-<index>` serves the whole domain. The counterpart hostname (with `www.` when the domain has none, without it otherwise) is added to the ingress and redirects to the hostname of the domain, and HTTP redirects to HTTPS (both with the status `308`).
- **Path domain**: with a path (`www.example.com/en`) the ingress serves only that path.
- **Certificate**: one TLS secret per hostname, domains with the same hostname share it.
- **`domains_urls.yaml`**: the generated file is a copy of `domains_urls.yaml.dist` of the application with the URL of the n-th entry of `DOMAINS` written to its n-th entry, so the order of `DOMAINS` has to match the domains of the application. The file is mounted in the containers.
- **Storefront**: it gets `DOMAIN_HOSTNAME_<number>` and `PUBLIC_GRAPHQL_ENDPOINT_HOSTNAME_<number>` of every domain, see [Pass environment variables to the containers](environment-variables.md).
- **HTTP auth**: a domain has it with `RUNNING_PRODUCTION=0` or when `FORCE_HTTP_AUTH_IN_PRODUCTION` lists it, see [Restrict access to the domains](access.md).
- **Check of the websites**: the last stage requests every domain and follows its redirects. A domain with HTTP auth is requested with `HTTP_AUTH_CREDENTIALS`, or with `username:password` when it is not set.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| A website answers with a status other than 200 or 401 in three attempts 10 seconds apart | End | Stops | `Check if website is running (<hostname>)` |
| A website answers with the status 401 | End | Skips the website | `URL could not be checked due to custom HTTP auth.` |

The log of a deployment with a domain checked at its end:

<!-- tests/scenarios/basic-production/expected/output.log -->
```text
Prepare Domains [OK]
...
Check if website is running (www.example.com) [OK]
```

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

The deployment does not delete the ingress of a removed domain and does not report it:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `ingress.networking.k8s.io/eshop-domain-<index>` | `DOMAINS` lists fewer domains than before, the ingresses are numbered from `0` in the order of `DOMAINS` | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

## Related pages

- [Restrict access to the domains](access.md): HTTP auth, whitelist, MCP ingress
- [Serve the domains through Cloudflare only](cloudflare.md): refuse requests that bypass Cloudflare
- [Pass environment variables to the containers](environment-variables.md): variables of the Storefront
- [Variables](../reference/variables.md): every variable in one place
