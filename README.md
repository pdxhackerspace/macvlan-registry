# macvlan-registry

[![CI](https://github.com/pdxhackerspace/macvlan-registry/actions/workflows/ci.yaml/badge.svg)](https://github.com/pdxhackerspace/macvlan-registry/actions/workflows/ci.yaml)
[![Ruby 4.0](https://img.shields.io/badge/ruby-4.0-blue?logo=ruby&logoColor=white)](https://www.ruby-lang.org/)
[![Rails 8.1](https://img.shields.io/badge/rails-8.1-blue?logo=rubyonrails&logoColor=white)](https://rubyonrails.org/)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Hands out IPv4 and MAC address pairs for Docker MACVLAN containers, so two
containers on the same segment never end up with the same address. Each pair
is a lease that lasts six months and can be paused, renewed or expired. People
sign in with Authentik or a single local account; admins see and manage
everything, users only their own leases. There is a JSON API for all of it,
including API keys, and a shell script that lets
[MemberZone](https://github.com/pdxhackerspace/member-zone)'s credential
manager issue addresses to members.

> **AI disclosure:** This project was written by AI under human oversight,
> following [these rules](https://github.com/romkey/rails-ai-rules/blob/main/RULES.md).

## Project breakdown

| Part | What it does |
|---|---|
| `lib/address_pool.rb`, `lib/mac_address.rb` | The pool: which addresses can be handed out, and each one's MAC (base MAC + the address's offset in the pool) |
| `lib/app_config.rb` | Reads and validates every environment variable at boot |
| `app/models/` | `Lease` (an address pair with an owner and an expiry), `ApiKey`, `User` |
| `app/services/leases/allocator.rb` | Picks the next free address under a database lock; reuses addresses of leases long expired |
| `app/controllers/concerns/authorization.rb` | Who may see and change what, shared by the web UI and the API |
| `app/controllers/`, `app/views/` | The web UI: plain server-rendered HTML; the only JavaScript is the copy buttons beside addresses |
| `app/controllers/api/v1/` | The JSON API |
| `scripts/member-zone/macvlan-registry` | MemberZone credential provider (sh + curl) |
| `skills/` | [Agent Skills](https://agentskills.io) for AI assistants: using the API, and setting up the MemberZone script |

## Technical details

- **Addresses.** Configure the subnet, optionally a range inside it and a
  gateway, and a base MAC. Address *n* of the range gets MAC *base + n*. The
  allocator takes the lowest address no lease holds. An expired lease keeps its
  address for 30 days in case a container is still using it; after that it can
  be reclaimed when the pool runs out.
- **Leases** are `active`, `paused` or `expired`, derived from `expires_at`
  and `paused_at`. Renewing sets the expiry six months from now. Pausing marks
  the lease without stopping its clock. Nothing runs in the background.
- **Sign-in.** Authentik over OpenID Connect; members of `OIDC_ADMIN_GROUP` are
  admins, re-checked at every sign-in. One local admin account from `.env`
  (bcrypt hash), rate limited. Sessions last 12 hours.
- **API.** `Authorization: Bearer <key>`; keys act as their owner and can be
  read-only. Leases, API keys, users and the network are all manageable through
  it. See [docs/api.md](docs/api.md).
- **MemberZone.** The script passes MemberZone's protocol JSON to
  `/api/v1/member_zone/*`. See [docs/member-zone.md](docs/member-zone.md).
- Talks to PostgreSQL, and to Authentik when OIDC is configured. Nothing else.

More: [docs/overview.md](docs/overview.md), [docs/configuration.md](docs/configuration.md).

## Running it

The image is `ghcr.io/pdxhackerspace/macvlan-registry`. Download
[`docker-compose.prod.yaml`](docker-compose.prod.yaml) and
[`.env.example`](.env.example), then:

```bash
cp .env.example .env    # set MACVLAN_*, SECRET_KEY_BASE, POSTGRES_PASSWORD, sign-in
docker compose -f docker-compose.prod.yaml run --rm app bin/rails local_admin:hash   # optional local account
docker compose -f docker-compose.prod.yaml up -d
```

It listens on port 3000; put it behind your TLS reverse proxy and set
`APP_URL` to the public `https://` URL. The container creates the database and
applies any pending migrations each time it starts, so upgrading is just pulling
the new image and running `up -d` again (set `SKIP_DB_PREPARE=1` to skip this).
The container runs read-only, as a non-root user, with every capability
dropped. `GET /up` is the health check.

## Development

Everything runs in Docker; nothing else needs installing.

```bash
cp .env.example .env              # MACVLAN_* and a LOCAL_ADMIN_* account are enough
docker compose up                 # http://localhost:3000
```

Tests (Minitest against a real PostgreSQL, 80% coverage floor) and lint
(RuboCop, Brakeman, bundler-audit, ShellCheck, `.env.example` check), exactly as CI runs them:

```bash
docker compose -f docker-compose.test.yaml run --rm test
docker compose -f docker-compose.lint.yaml run --rm lint
docker compose -f docker-compose.lint.yaml run --rm secrets
```

The YAML, workflow, Dockerfile and secret checks run through
[pre-commit](https://pre-commit.com): `pipx run pre-commit install` to run them
on every commit.

`main` is protected: changes go through pull requests, which merge once the
`ci` check passes. Releases are cut by hand from the Actions tab
(**release → Run workflow**, pick patch, minor or major); the newest `v*` tag is
the version, and there is no version file. See
[pdxhackerspace/ci-workflows](https://github.com/pdxhackerspace/ci-workflows).

## License

[MIT](LICENSE)
