# Configuration

Everything comes from environment variables, read once at boot by
`lib/app_config.rb`. A missing or invalid value stops the app with a message
naming the variable. `.env.example` lists them all with dummy values.

## Address pool

| Variable | Default | Meaning |
|---|---|---|
| `MACVLAN_SUBNET` | required | The MACVLAN network in CIDR form, e.g. `192.168.50.0/24`. IPv4 only. |
| `MACVLAN_BASE_MAC` | required | The MAC address that goes with the first address of the pool, e.g. `02:42:c0:a8:32:00`. Must be unicast and locally administered: the first octet ends in `2`, `6`, `a` or `e`. |
| `MACVLAN_RANGE_START` | first host address | First address handed out. Must be inside the subnet. |
| `MACVLAN_RANGE_END` | last host address | Last address handed out. Must be inside the subnet. |
| `MACVLAN_GATEWAY` | none | Never handed out, and shown to users and API clients. |

Each address in the range has an index: its offset from `MACVLAN_RANGE_START`.
Its MAC address is `MACVLAN_BASE_MAC` plus that index. With the example values
and `MACVLAN_RANGE_START=192.168.50.100`, `192.168.50.110` gets
`02:42:c0:a8:32:0a`.

Limits, checked at boot: the range holds at most 65,536 addresses, and
`MACVLAN_BASE_MAC` plus the range size must not change the MAC's first octet
(which would make some MACs multicast or vendor-assigned). For a /31 or /32
every address is usable (RFC 3021); otherwise the network and broadcast
addresses are skipped.

**Changing these later.** Existing leases keep the addresses stored with them.
The Network page lists leases now outside the pool, and their `in_pool` is
`false` in the API. New leases come only from the new pool. An address or MAC
held by an old lease is skipped.

## Leases

| Variable | Default | Meaning |
|---|---|---|
| `LEASE_DEFAULT_MONTHS` | `6` | Lifetime of a new or renewed lease, 1 to 120. Admins may choose another for one lease. |
| `LEASE_REUSE_GRACE_DAYS` | `30` | Days an expired lease keeps its address before the allocator may reuse it, 0 to 3650. |
| `LEASE_MAX_PER_USER` | `10` | Most unexpired leases a non-admin may hold. Admins and MemberZone are not limited. |

## Sign-in

At least one method should be configured, or nobody can sign in to the web UI.

| Variable | Default | Meaning |
|---|---|---|
| `OIDC_ISSUER` | none | Issuer URL of the Authentik application, e.g. `https://auth.example.org/application/o/macvlan-registry/`. Discovery is used, so the URL must serve `.well-known/openid-configuration`. |
| `OIDC_CLIENT_ID` | none | Client ID of the Authentik OAuth2/OpenID provider. |
| `OIDC_CLIENT_SECRET` | none | Its client secret. |
| `OIDC_ADMIN_GROUP` | none | Name of the Authentik group whose members are admins. Read from the `groups` claim at every sign-in. Unset: nobody is an admin through OIDC. |
| `LOCAL_ADMIN_USERNAME` | none | Username of the one local account, which is always an admin. |
| `LOCAL_ADMIN_PASSWORD_HASH` | none | bcrypt hash of its password. Print one with `bin/rails local_admin:hash`, which prompts for the password. Keep the single quotes it prints. |

The three `OIDC_` connection variables are all or none; `LOCAL_ADMIN_` the two
together. In Authentik: create an OAuth2/OpenID provider (confidential client,
scopes `openid email profile`) with redirect URI
`<APP_URL>/auth/authentik/callback`, and an application for it.

## App

| Variable | Default | Meaning |
|---|---|---|
| `APP_URL` | none | Public URL, e.g. `https://macvlan.example.org`. Required with OIDC (it builds the redirect URI). When it starts with `https://` the app sets secure cookies and HSTS and redirects HTTP to HTTPS (except `/up`). |
| `SECRET_KEY_BASE` | required in production | Signs session cookies. `openssl rand -hex 64`. |
| `PORT` | `3000` | Port Puma listens on, and the host port in `docker-compose.prod.yaml`. |
| `MACVLAN_REGISTRY_TAG` | `latest` | Image tag `docker-compose.prod.yaml` runs. |
| `RAILS_LOG_LEVEL` | `info` | |
| `RAILS_MAX_THREADS` | `3` | Puma threads and database connections. |
| `WEB_CONCURRENCY` | `1` | Keep at 1: the sign-in rate limit is held in process memory. |
| `APP_VERSION` | `dev` | Baked into released images; shown in the page footer. |

## Database

| Variable | Default | Meaning |
|---|---|---|
| `POSTGRES_PASSWORD` | required by `docker-compose.prod.yaml` | Password of the bundled Postgres; the compose file passes it to the app as `DB_PASSWORD`. |
| `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD` | `localhost`, `5432`, `postgres`, none | Connection, when not using the compose files' values. |
| `DB_NAME` | `macvlan_registry_<environment>` | |
| `DATABASE_URL` | none | One URL instead of the `DB_` settings; overrides them. |
| `SKIP_DB_PREPARE` | `0` | `1` stops the production image's entrypoint from running `bin/rails db:prepare` (create the database, apply pending migrations) on start. |
