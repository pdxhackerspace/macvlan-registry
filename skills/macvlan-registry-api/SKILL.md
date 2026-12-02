---
name: macvlan-registry-api
description: Lease, renew, pause, expire or look up IPv4 + MAC address pairs for Docker MACVLAN containers through the macvlan-registry JSON API, and manage its API keys. Use when someone wants an address for a container, wants to check or extend a lease, or wants to script the registry.
---

# Using the macvlan-registry API

macvlan-registry hands out IPv4 addresses with a matching MAC address for
Docker MACVLAN containers. Each pair is a **lease** with an owner and an
expiry (six months by default). Full reference:
[docs/api.md](https://github.com/pdxhackerspace/macvlan-registry/blob/main/docs/api.md).

## What you need

- The registry's URL, e.g. `https://macvlan.example.org`. Ask if you don't know it.
- An API key (`mvr_...`). The person makes one on the registry's **API keys**
  page. Read it from an environment variable such as `MACVLAN_REGISTRY_API_KEY`;
  never write it into files, commands you echo, or chat.

Pass the key from a file, so it does not appear in the process list or shell
history:

```bash
umask 077; headers=$(mktemp); trap 'rm -f "$headers"' EXIT
printf 'Authorization: Bearer %s\n' "$MACVLAN_REGISTRY_API_KEY" > "$headers"
api() { curl -sS --fail-with-body -H "@$headers" -H 'Content-Type: application/json' "$@"; }
URL=https://macvlan.example.org/api/v1
```

Check the key works and whether it belongs to an admin:

```bash
api "$URL/me"        # {"user": {"username": ..., "admin": true|false}, "api_key": {...}}
```

## Permissions

A key acts as its owner. A **user** sees and changes only their own leases and
keys; someone else's lease is a `404`. An **admin** sees everything and may
also pass `owner`, `ipv4_address` and `months`. Anyone else passing those gets
`403`. A **read-only** key may only `GET`.

## Common tasks

Lease the next free address:

```bash
api -X POST "$URL/leases" -d '{"name": "octoprint", "hostname": "octoprint.lab"}'
```

The response's `lease` has `ipv4_address`, `mac_address`, `network`,
`gateway`, `state` and `expires_at`. Use them with Docker:

```bash
docker run --network <macvlan-network> --ip 192.168.50.103 --mac-address 02:42:c0:a8:32:03 ...
```

To make a create safe to retry, send a unique `request_id`: repeating the same
request returns the same lease (`200`) instead of making another.

| Task | Request |
|---|---|
| List leases | `api "$URL/leases"`; filter with `?state=active`, `paused` or `expired`; admins also `?owner=alice` |
| One lease | `api "$URL/leases/7"` |
| Rename or annotate | `api -X PATCH "$URL/leases/7" -d '{"note": "rack 2"}'` (`name`, `hostname`, `note`) |
| Choose a MAC | On create or `PATCH`: `-d '{"mac_address": "02:42:aa:bb:cc:dd"}'` (unicast, locally administered); `null` resets it to the address's default |
| Renew for another six months | `api -X POST "$URL/leases/7/renew"` (admins: `-d '{"months": 12}'`) |
| Pause / resume | `api -X POST "$URL/leases/7/pause"`, `.../resume` |
| Expire now | `api -X POST "$URL/leases/7/expire"` |
| Delete | `api -X DELETE "$URL/leases/7"` |
| Network settings | `api "$URL/network"` (subnet, netmask, gateway; admins also usage) |
| Admin: move a lease to another address | `api -X PATCH "$URL/leases/7" -d '{"ipv4_address": "192.168.50.160"}'` |
| Admin: lease a chosen address for someone | `api -X POST "$URL/leases" -d '{"name": "nas", "owner": "bob@example.org", "ipv4_address": "192.168.50.150"}'` |

**Expire versus delete.** Expiring keeps the address reserved for a grace
period (30 days by default) in case a container still uses it; deleting frees
it at once. Prefer expire unless the person is sure the address is unused.
Confirm with the person before deleting or expiring a lease they did not name.

State is `active`, `paused` or `expired`. Pausing does not stop the clock:
a paused lease still expires on its date. Renewing an expired lease that has
not been reclaimed revives it with the same address.

## API keys

| Task | Request |
|---|---|
| List | `api "$URL/api_keys"` (`?include_revoked=true` for all) |
| Create | `api -X POST "$URL/api_keys" -d '{"name": "ci", "read_only": true}'` |
| Rename | `api -X PATCH "$URL/api_keys/3" -d '{"name": "laptop"}'` |
| Revoke | `api -X DELETE "$URL/api_keys/3"` |

The `token` appears **only** in the create response. Hand it to the person to
store (or write it straight into the secret store they name); it cannot be
shown again. Admins may create a key for someone else with `"owner"`.
Revoking the key you are using ends your access.

## Errors

Errors are `{"error": {"code", "message", "details"}}`.

| Status and code | Meaning and what to do |
|---|---|
| `401 unauthorized` | Key missing, wrong, revoked or expired. Ask for a new key |
| `403 forbidden` | Admin-only option, or not your record. Drop the option or ask an admin |
| `403 read_only` | Read-only key used to change something |
| `404 not_found` | No such record, or it belongs to someone else |
| `409 pool_exhausted` | No free addresses. Ask an admin; expired leases free up after the grace period |
| `409 quota_exceeded` | The user has the most leases allowed. Expire or delete one |
| `409 address_unavailable` | The requested address or MAC is taken, or the address is outside the pool |
| `409 invalid_address` | The MAC is malformed, multicast or not locally administered (first octet x2, x6, xa or xe) |
| `422 invalid` | Validation failed; `details` names the fields |
