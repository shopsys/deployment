[Documentation](../../README.md#documentation) / [Guides](../../README.md#guides)

# Restrict access to the domains

The domains of an environment outside production are protected by HTTP auth, and a separate ingress publishes the MCP paths of the first domain without it.
A project changes the credentials, lets trusted addresses skip the HTTP auth, restricts the MCP ingress to addresses or switches it off.

| At a glance | |
| --- | --- |
| **You set** | `HTTP_AUTH_CREDENTIALS`, `WHITELIST_IPS`, `DEFAULT_WHITELIST_IPS`, `MCP_INGRESS_ENABLED`, `MCP_IP_WHITELIST` |
| **Where** | `deploy/basicHttpAuth`, `deploy-project.sh`, CI/CD variable |
| **Default** | HTTP auth on every domain unless `RUNNING_PRODUCTION=1`, no address skips it, the MCP ingress is published for every address |
| **Cluster** | Nothing extra |

## Setup

Change the HTTP auth credentials, let IP addresses skip the HTTP auth, restrict the MCP ingress to IP addresses or switch it off.

### Change the HTTP auth credentials

The htpasswd file `deploy/basicHttpAuth` of project-base holds the login `shopsys` and the password `shopsys`, see [basicHttpAuth](https://github.com/shopsys/shopsys/blob/HEAD/project-base/app/deploy/basicHttpAuth).

1. Generate the line of a login:

   ```bash
   htpasswd -nb username password
   ```

2. Replace the line in the htpasswd file the deployment creates the secret from (`BASIC_AUTH_PATH`), or add the line to it.
3. Set the credentials the check of the websites and the TTFB probes sign in with, in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`. A CI/CD variable works as well.

   ```diff
     function deploy() {
         DOMAINS=(
             DOMAIN_HOSTNAME_1
         )

   +     HTTP_AUTH_CREDENTIALS="username:password"
   +
         ...
   ```

### Let IP addresses skip the HTTP auth

Addresses and ranges, separated by commas, skip the HTTP auth of a domain that has it.
There are two places to list them, the deployment merges both:

- **`WHITELIST_IPS`** is a CI/CD variable of one environment, for addresses that are not public, e.g.:

  ```text
  192.0.2.10, 198.51.100.0/24
  ```

- **`DEFAULT_WHITELIST_IPS`** is set in `deploy-project.sh` and holds the addresses shared by all environments. Declare it in the `deploy()` function right after `DOMAINS`:

  ```diff
    function deploy() {
        DOMAINS=(
            DOMAIN_HOSTNAME_1
        )

  +     DEFAULT_WHITELIST_IPS="192.0.2.10, 203.0.113.0/24"
  +
        ...
  ```

> [!NOTE]
> The whitelist is not a restriction. A listed address skips the HTTP auth, every other address still gets in with the credentials, and a domain without HTTP auth ignores the whitelist and answers every address.

### Restrict the MCP ingress to IP addresses

Set `MCP_IP_WHITELIST` to the addresses or ranges that may reach the ingress `eshop-mcp`, typically the egress ranges of a VPN, as a CI/CD variable or in `deploy-project.sh`:

```text
203.0.113.0/24,198.51.100.10/32
```

Without it every address can reach the ingress.

### Switch off the MCP ingress

Set `MCP_INGRESS_ENABLED=0` in the `deploy()` function of `deploy-project.sh`, right after `DOMAINS`, or as a CI/CD variable.
Any value other than `1` leaves the ingress out.

```diff
  function deploy() {
      DOMAINS=(
          DOMAIN_HOSTNAME_1
      )

+     MCP_INGRESS_ENABLED=0
+
      ...
```

## Options

| Variable | Default | Set in | Description |
| --- | --- | --- | --- |
| `DEFAULT_WHITELIST_IPS` | Not set | `deploy-project.sh` | Comma-separated addresses or ranges that skip the HTTP auth on every environment, merged with `WHITELIST_IPS`. |
| `HTTP_AUTH_CREDENTIALS` | Not set | Either | The `username:password` the check of the websites and the TTFB probes sign in with on the domains with HTTP auth. |
| `MCP_INGRESS_ENABLED` | `1` | Either | `1` publishes the MCP paths of the first domain by the ingress `eshop-mcp`, which has no HTTP auth. |
| `MCP_IP_WHITELIST` | Not set | Either | Comma-separated addresses or ranges allowed to reach the ingress `eshop-mcp`. |
| `RUNNING_PRODUCTION` | Required | CI/CD variable | `1` for a production environment, whose domains have no HTTP auth unless listed in `FORCE_HTTP_AUTH_IN_PRODUCTION`. |
| `WHITELIST_IPS` | Not set | CI/CD variable | Comma-separated addresses or ranges that skip the HTTP auth on this environment, merged with `DEFAULT_WHITELIST_IPS`. |

All variables are listed in [Variables](../reference/variables.md).

## What happens during the deployment

The deployment creates the secret of the HTTP auth, sets the HTTP auth and the whitelist on the ingress of every domain that has it, and renders the MCP ingress.

- **HTTP auth**: a domain has it with `RUNNING_PRODUCTION=0` or when `FORCE_HTTP_AUTH_IN_PRODUCTION` lists it, see [Add and remove domains](domains.md). The secret `http-auth` is created from the htpasswd file (`BASIC_AUTH_PATH`) in the same cases.
- **Whitelist**: the merged addresses are set on the ingresses of the domains with HTTP auth, which then accept a listed address or valid credentials. Whitespace is dropped.
- **MCP ingress**: `eshop-mcp` publishes `/_mcp`, `/mcp/oauth`, `/.well-known/oauth-authorization-server` and `/.well-known/oauth-protected-resource` of the first domain, also when that domain has a path. It reuses the TLS secret of the first domain, is rendered whether or not the first domain has HTTP auth, and `MCP_IP_WHITELIST` is set on it as the allowed source range.
- **Check of the websites**: it signs in to the domains with HTTP auth by `HTTP_AUTH_CREDENTIALS`, or by `username:password` when it is not set, see [Add and remove domains](domains.md).
- **TTFB probes**: they sign in by `HTTP_AUTH_CREDENTIALS` too, see [Monitor the time to first byte](ttfb-monitoring.md).

> [!NOTE]
> Basic auth and the Bearer token of the MCP client use the same `Authorization` header, so the MCP paths are served without HTTP auth. The application protects `/_mcp` by the Bearer token, and the OAuth paths are public by the OAuth specification.

| Check | Stage | Result | Message in the log |
| --- | --- | --- | --- |
| The secret of the HTTP auth cannot be created | Cluster check | Stops | `Create or update secret for http auth` |

The log of a deployment that creates the secret:

<!-- tests/scenarios/forced-http-auth-in-production/expected/output.log -->
```text
Prepare namespace to run project:
    ...
    Create or update secret for http auth [OK]
```

The ingresses need the ingress controller every installation needs, see [Installation](../getting-started/installation.md).
All checks are listed in [Deployment checks](../reference/deployment-checks.md).

The ingress `eshop-mcp` and the secret `http-auth` stay in the namespace when the deployment stops applying them, and the deployment does not delete or report them:

| Resource | Left behind when | What the deployment does |
| --- | --- | --- |
| `ingress.networking.k8s.io/eshop-mcp` | `MCP_INGRESS_ENABLED` is set to a value other than `1` | Nothing |
| `secret/http-auth` | `RUNNING_PRODUCTION=1` and `FORCE_HTTP_AUTH_IN_PRODUCTION` lists no domain | Nothing |

All resources are listed in [Resources that are no longer deployed](../reference/leftover-resources.md).

## Related pages

- [Add and remove domains](domains.md): which domains have HTTP auth
- [Serve the domains through Cloudflare only](cloudflare.md): refuse requests that bypass Cloudflare
- [Monitor the time to first byte](ttfb-monitoring.md): probes of domains with HTTP auth
- [Configure the components](components.md): the whitelist of the RabbitMQ management
- [Variables](../reference/variables.md): every variable in one place
