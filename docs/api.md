# API

JSON over HTTPS under `/api/v1`. Every request needs an API key:

```bash
curl -H "Authorization: Bearer $KEY" https://macvlan.example.org/api/v1/leases
```

Make a key on the **API keys** page or with `POST /api/v1/api_keys`. A key acts
as its owner: an admin's key can do everything, a user's key only what that
user can. A read-only key may only make `GET` requests. Send bodies as JSON
(`Content-Type: application/json`).

Errors look like `{"error": {"code": "...", "message": "...", "details": {...}}}`:

| Status | `code` | When |
|---|---|---|
| 400 | `bad_request` | Malformed body or parameter |
| 401 | `unauthorized` | Missing, wrong, revoked or expired key |
| 403 | `forbidden`, `read_only` | Not allowed for this key's owner, or a write with a read-only key |
| 404 | `not_found` | Doesn't exist, or belongs to someone else (non-admins) |
| 409 | `pool_exhausted`, `address_unavailable`, `invalid_address` (unusable MAC), `quota_exceeded`, `conflict` | Can't allocate |
| 422 | `invalid` | Validation failed; `details` has the fields |

## Leases

A lease is one IPv4 address plus its MAC address. The MAC is the base MAC plus
the address's index in the pool unless one was chosen.

```json
{
  "id": 7, "name": "octoprint", "hostname": "octoprint.lab", "note": null,
  "state": "active",
  "ipv4_address": "192.168.50.103", "mac_address": "02:42:c0:a8:32:03",
  "network": "192.168.50.0/24", "gateway": "192.168.50.1", "in_pool": true,
  "owner": {"id": 2, "username": "alice", "email": "alice@example.org", "name": "Alice"},
  "expires_at": "2027-06-01T18:00:00Z", "paused_at": null, "request_id": null,
  "created_at": "2026-12-01T18:00:00Z", "updated_at": "2026-12-01T18:00:00Z"
}
```

`state` is `active`, `paused` or `expired`. Expiry wins: a paused lease whose
date passes is `expired`. Pausing does not stop the clock.

| Method and path | Does |
|---|---|
| `GET /leases` | List. `?state=active\|paused\|expired`; admins also `?owner=<id, email or username>` |
| `GET /leases/:id` | One lease |
| `POST /leases` | Create. Body: `name` (required), `hostname`, `note`, `request_id`, `mac_address` (a unicast, locally administered MAC; default: base MAC + the address's index). Admins also: `owner`, `ipv4_address` (a specific free address), `months` (1–120). `201`, or `200` with the existing lease if `request_id` was used before |
| `PATCH /leases/:id` | Change `name`, `hostname`, `note`, `mac_address` (`null` or `""` resets it to the address's default). Admins also `ipv4_address` (another free pool address); a default MAC follows the address, a chosen one stays |
| `DELETE /leases/:id` | Delete. The address is free again at once. `204` |
| `POST /leases/:id/pause` | Mark paused |
| `POST /leases/:id/resume` | Clear the pause |
| `POST /leases/:id/renew` | Expire `LEASE_DEFAULT_MONTHS` from now (admins: `months` in the body) |
| `POST /leases/:id/expire` | Expire now. The address stays reserved for `LEASE_REUSE_GRACE_DAYS` |

```bash
curl -X POST -H "Authorization: Bearer $KEY" -H 'Content-Type: application/json' \
  -d '{"name": "octoprint", "hostname": "octoprint.lab"}' \
  https://macvlan.example.org/api/v1/leases

curl -X POST -H "Authorization: Bearer $KEY" https://macvlan.example.org/api/v1/leases/7/renew
```

**How addresses are chosen.** The lowest address in the pool that no lease
holds. If none is free, the lease that expired longest ago, if it is past the
grace period, is deleted and its address reused. Otherwise `409 pool_exhausted`.

## API keys

```json
{"id": 3, "name": "ci", "prefix": "mvr_8fK2aZ", "state": "active", "read_only": false,
 "owner": {...}, "expires_at": null, "revoked_at": null, "last_used_at": "...", "created_at": "..."}
```

| Method and path | Does |
|---|---|
| `GET /api_keys` | List usable keys (`?include_revoked=true` for all) |
| `GET /api_keys/:id` | One key |
| `POST /api_keys` | Create. Body: `name` (required), `read_only`, `expires_at` (ISO 8601). Admins also `owner`. The response alone includes `token`: store it, it is never shown again |
| `PATCH /api_keys/:id` | Rename (`name`) |
| `DELETE /api_keys/:id` | Revoke. A key may revoke itself. `204` |

## Users, identity, network

| Method and path | Who | Does |
|---|---|---|
| `GET /me` | anyone | The key's owner and the key |
| `GET /users`, `GET /users/:id` | admins | Users |
| `POST /users` | admins | Add a user (`email`, `username`, `name`) to own leases before they sign in |
| `DELETE /users/:id` | admins | Delete a user with their leases and keys. Not yourself or the local account |
| `GET /network` | anyone | `network`, `netmask`, `prefix`, `gateway`; admins also the range, base MAC, `size` and `usage` |
| `GET /up` | no key | Health check (outside `/api/v1`) |

## MemberZone

`POST /api/v1/member_zone/{health,issue,revoke,pause,resume}` speak
MemberZone's credential provider protocol for the bundled script. Admin keys
only. See [member-zone.md](member-zone.md).
