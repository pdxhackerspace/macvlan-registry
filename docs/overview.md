# macvlan-registry overview

**What:** hands out IPv4 + MAC address pairs for Docker MACVLAN containers, as leases that expire.
**Runs as:** Rails 8.1 web app and JSON API on port 3000 (Puma), one container.
**Talks to:** PostgreSQL; Authentik (OIDC sign-in); is called by MemberZone's credential manager.

## Files

- `lib/app_config.rb`: every environment variable, validated at boot (`AppConfig.current`).
- `lib/address_pool.rb`, `lib/mac_address.rb`: pool arithmetic; MAC = base MAC + address index. No Rails.
- `app/models/lease.rb`: one address pair; state (active/paused/expired) derived from timestamps.
- `app/models/api_key.rb`: bearer tokens, stored as SHA-256 digests; read-only flag.
- `app/models/user.rb`: owners; `admin` from the Authentik group, `local` for the .env account.
- `app/services/leases/allocator.rb`: picks the address under a Postgres advisory lock; reclaims old expired leases.
- `app/services/leases/usage.rb`: pool usage counts.
- `app/services/users/from_oidc.rb`: OIDC claims to a User.
- `app/services/member_zone/issue.rb`: MemberZone `issue`.
- `app/controllers/concerns/authorization.rb`: who sees what; shared by UI and API.
- `app/controllers/*`: web UI (server-rendered). `app/controllers/api/v1/*`: JSON API.
- `app/serializers/*`: API JSON shapes.
- `app/assets/javascripts/copy.js`: the only JavaScript; copy buttons from `ApplicationHelper#copyable`.
- `scripts/member-zone/macvlan-registry`: sh + curl credential program for MemberZone.
- `scripts/check-env-*.rb`: pre-commit checks for `.env.example` and leaked secrets.
- `test/`: Minitest; `lib/`, `models/`, `services/`, `integration/` (UI, `api/`, the script against a live server).
- `Dockerfile`: `dev` and `production` stages. `docker-compose.yaml` (dev), `.test`, `.lint`, `.prod`.

## Conventions

- Configuration only from environment variables; see docs/configuration.md. Update `.env.example` with any change.
- Every record lookup goes through `visible_leases` / `visible_api_keys`; never `Lease.find` in a controller.
- Lease state is never stored. Expiry is computed on read; there are no background jobs.
- Style: RuboCop config in `.rubocop.yml` (single quotes, 120 columns). `bin/lint` runs all Ruby checks.
- Rules: https://github.com/romkey/rails-ai-rules/blob/main/RULES.md
