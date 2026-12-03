# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/). Versions are the repository's `v*`
tags; each GitHub Release lists the changes it shipped.

## [Unreleased]

### Added

- Leases of an IPv4 address and a MAC address derived from it, from a pool set
  by `MACVLAN_SUBNET`, `MACVLAN_RANGE_START`/`_END`, `MACVLAN_GATEWAY` and
  `MACVLAN_BASE_MAC`.
- Six-month lifetime (`LEASE_DEFAULT_MONTHS`); pause, resume, renew, expire;
  expired addresses reserved for `LEASE_REUSE_GRACE_DAYS` before reuse;
  per-user limit `LEASE_MAX_PER_USER`.
- Sign-in with Authentik (OIDC), admins from `OIDC_ADMIN_GROUP`, and one local
  admin account from `.env`.
- Web UI for leases, API keys, users and the network.
- JSON API for leases, API keys, users and the network, with read-only keys.
- MemberZone credential provider script and `/api/v1/member_zone/*` endpoints.
- Docker image, compose files for development, tests, lint and production.
- Agent skills: `skills/macvlan-registry-api` (using the API) and
  `skills/macvlan-registry-member-zone` (installing and troubleshooting the
  MemberZone script).
- The production image's entrypoint runs `bin/rails db:prepare` on every
  container start, so migrations apply automatically (`SKIP_DB_PREPARE=1`
  turns it off). The separate `migrate` compose service is gone.
- Choose a lease's MAC address when creating or editing it, in the web UI and
  the API (`mac_address`). Left blank, it is the MAC that goes with the
  address, shown as the default.
- Admins can move a lease to another address when editing it (`ipv4_address`
  on `PATCH /api/v1/leases/:id`). A default MAC follows the address.
- Copy buttons beside IPv4 and MAC addresses in the web UI.

### Changed

- Non-admins who send `ipv4_address` when updating a lease are refused rather
  than ignored, as on create.
