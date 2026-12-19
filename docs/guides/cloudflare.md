[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Serve the domains through Cloudflare only

The deployment makes the ingresses of the domains answer 403 to every request that does not come through Cloudflare.
A project whose domains are behind Cloudflare wants it, so nobody can bypass Cloudflare by calling the origin directly.

| At a glance | |
| --- | --- |
| **You set** | `USING_CLOUDFLARE`, `CLOUDFLARE_EXCLUDED_DOMAINS` |
| **Where** | `deploy-project.sh`, CI/CD variable |
| **Default** | Off |
| **Cluster** | Settings of ingress-nginx, see Cluster requirements below |

## Setup

1. Make sure the cluster meets the requirements of ingress-nginx under Cluster requirements below, the ingresses are refused or left unprotected otherwise.
2. Switch the protection on in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`, or set the CI/CD variable `USING_CLOUDFLARE`.
   Every domain is protected by default.
   To keep a domain reachable directly on the origin (for example a domain that is not behind Cloudflare), list it in the array `CLOUDFLARE_EXCLUDED_DOMAINS` right after `USING_CLOUDFLARE`:

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
             DOMAIN_HOSTNAME_2
         )

   +     USING_CLOUDFLARE=1
   +
   +     CLOUDFLARE_EXCLUDED_DOMAINS=(
   +         DOMAIN_HOSTNAME_2
   +     )
   +
         ...
   ```

3. Run the deployment.
4. Check the result: a request sent directly to the origin has to get 403.

   ```bash
   curl -sk -o /dev/null -w '%{http_code}\n' --resolve www.example.com:443:<origin-ip> https://www.example.com/
   ```

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `CLOUDFLARE_EXCLUDED_DOMAINS` | Not set | `deploy-project.sh` | The names of the variables of the domains that stay reachable directly on the origin with `USING_CLOUDFLARE=1`. |
| `USING_CLOUDFLARE` | `0` | Either | `1` makes the ingresses of every domain answer 403 to the requests that do not come through Cloudflare. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The ingress of every protected domain (`eshop-domain-<index>`) and the MCP ingress (`eshop-mcp`) start their `configuration-snippet` with this line:

```nginx
if ($proxy_protocol_addr_trusted = 0) { return 403; }
```

A request sent directly to the origin gets 403 before any redirect and before the HTTP auth.
The HTTP auth with `WHITELIST_IPS` works as before for the requests that come through Cloudflare.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| `render_ingress` gets an index that is not a domain of `DOMAINS` | Preparation | Stops | `add_cloudflare_origin_guard: "<index>" is not an index of a domain in DOMAINS` |

All checks are listed in [Deployment checks](../reference/deployment-checks.md).

What the protection means for the project:

- Everything that reaches a protected domain outside Cloudflare and outside the trusted ranges gets 403, for example an external monitoring or an integration that calls the origin directly.
- The MCP ingress is published through the first domain of `DOMAINS`, so it is protected unless that domain is in `CLOUDFLARE_EXCLUDED_DOMAINS`.
- When the domains of one hostname differ in the protection (a domain with a path in `CLOUDFLARE_EXCLUDED_DOMAINS`), the MCP ingress follows the first domain of `DOMAINS` and the redirect hostname (with or without `www.`) follows one of them. Keep the domains of a hostname together.
- The RabbitMQ management has its own hostname and whitelist and is not affected.
- An `Ingress` of the project that publishes other paths of a protected domain has to refuse the direct requests too, its paths stay reachable on the origin otherwise.
  An ingress rendered by `render_ingress` gets the line automatically, add it to the beginning of the `configuration-snippet` of any other one.

> [!NOTE]
> The address of the visitor is not read from the `CF-Connecting-IP` header by a `server-snippet`: such a snippet applies to the whole hostname and trusts the header of a request sent directly to the origin, so anybody could pass the IP whitelist and the HTTP auth with a forged address.
> The deployment does not check the ingresses of the project: when any `Ingress` of the hostname, also one deployed from elsewhere, contains `real_ip_header CF-Connecting-IP;`, remove it.

<details>
<summary>Cluster requirements</summary>

Ask the administrator of the cluster whether it meets these requirements.

The cluster needs:

- **ingress-nginx 1.13.0 or newer** with `use-proxy-protocol` and `use-forwarded-headers` both enabled: the controller defines `$proxy_protocol_addr_trusted` from 1.13.0 and only then. It is a name from the template of the controller, check that it still exists after an upgrade of the controller. Verified with `rke2-ingress-nginx` 1.15.1. With a controller older than 1.13.0 the Ingress is accepted, but nginx refuses the generated configuration: the controller keeps the previous configuration and applies no further change of any Ingress until this one is fixed.
- **`proxy-real-ip-cidr`** containing the [Cloudflare ranges](https://www.cloudflare.com/ips/) and the internal network of the cluster. The ranges are maintained by Cloudflare, not by the package.
- **Snippet annotations allowed**, as the ingresses of the package use `configuration-snippet`: the ConfigMap of the controller needs both `allow-snippet-annotations: "true"` and `annotations-risk-level: Critical`, the defaults are `false` and `High`, see the [ConfigMap of ingress-nginx](https://kubernetes.github.io/ingress-nginx/user-guide/nginx-configuration/configmap/). Without them:
  - with the admission webhook active, the webhook refuses the Ingress and the deployment stops when it applies the ingresses (`Deploy Webserver and PHP-FPM container`), with the message `... annotation cannot be used. Snippet directives are disabled by the Ingress administrator` or `annotation group ConfigurationSnippet contains risky annotation based on ingress configuration`
  - with `allow-snippet-annotations` off and no admission webhook, the Ingress is accepted and the snippet is dropped without any error, so the domain is published without the protection
- **Ports of the controller reachable only through the load balancer**: the controller trusts the address in the PROXY protocol header, so whoever can connect to the controller directly can claim a Cloudflare address.

To check it:

```bash
kubectl get pods --namespace=<ingress-nginx-namespace> --output=jsonpath='{.items[*].spec.containers[*].image}'
kubectl get configmap <ingress-nginx-configmap> --namespace=<ingress-nginx-namespace> --output=yaml
```

Example configuration:

```yaml
# ConfigMap of the ingress-nginx controller
apiVersion: v1
kind: ConfigMap
metadata:
    name: <ingress-nginx-configmap>
    namespace: <ingress-nginx-namespace>
data:
    use-proxy-protocol: "true"
    use-forwarded-headers: "true"
    proxy-real-ip-cidr: "<cloudflare-ranges>,<cluster-network>"
    allow-snippet-annotations: "true"
    annotations-risk-level: Critical
```

</details>

## Related pages

- [Restrict access to the domains](access.md): HTTP auth and the IP whitelist of the protected domains
- [Add and remove domains](domains.md): the domains the protection applies to
- [Customize the manifests](customizing-manifests.md): own ingresses of a protected domain
- [Variables](../reference/variables.md): all variables in one place
