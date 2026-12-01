---
name: macvlan-registry-member-zone
description: Install, configure, test and troubleshoot the macvlan-registry credential provider script for MemberZone's credential manager, which lets members be issued MACVLAN IPv4 + MAC addresses. Use when setting up the provider in MemberZone, when it shows as unhealthy or not configured, or when an issue, revoke, pause or resume fails.
---

# The macvlan-registry MemberZone provider

[MemberZone](https://github.com/pdxhackerspace/member-zone) runs one small
program per credential provider. macvlan-registry ships one:
`scripts/member-zone/macvlan-registry`, POSIX `sh` plus `curl`. Every action
except `describe` posts MemberZone's protocol JSON to the registry's
`/api/v1/member_zone/<action>` endpoint and prints the answer.
Reference: [docs/member-zone.md](https://github.com/pdxhackerspace/macvlan-registry/blob/main/docs/member-zone.md)
and MemberZone's [docs/credentials.md](https://github.com/pdxhackerspace/member-zone/blob/main/docs/credentials.md).

## Set it up

1. **An admin API key.** In the registry, as an admin: **API keys → New API
   key**, name `memberzone`, owner an admin, not read-only. The key must be an
   admin's because it issues leases for any member. The person copies the
   token; never paste it into chat or a file in a repository.
2. **Install the script** where MemberZone looks for credential programs,
   executable:
   ```bash
   curl -fsSLo macvlan-registry \
     https://raw.githubusercontent.com/pdxhackerspace/macvlan-registry/main/scripts/member-zone/macvlan-registry
   install -m 755 macvlan-registry "$ACCESS_SCRIPTS_DIR/credential/"
   ```
   Read the script before installing it; it is short. MemberZone refuses
   files that are not executable or that symlink outside its directories.
3. **Add the provider** in MemberZone: **Settings → Credential providers →
   New**, program `macvlan-registry`, no arguments, environment:
   ```
   MACVLAN_REGISTRY_URL=https://macvlan.example.org
   MACVLAN_REGISTRY_API_KEY=<token from step 1>
   ```
   Optional: `MACVLAN_REGISTRY_TIMEOUT` (seconds, default 20; MemberZone kills
   `health` after 15 and the rest after 30). Save, then **Refresh schema**.
4. Set the provider's **most per member** in MemberZone; the registry's own
   per-user limit does not apply to MemberZone.

Expected: the schema shows "MACVLAN address" with fields `ipv4_address`,
`mac_address`, `network` (none secret) and actions issue, revoke, health,
pause, resume; health is OK with "N of M addresses free".

## Test it by hand

Run it as MemberZone does, from an empty environment, on the MemberZone host
or in its container. Put the key in the environment from wherever the person
keeps it, not on the command line:

```bash
env -i PATH="$PATH" MACVLAN_REGISTRY_URL=https://macvlan.example.org \
  MACVLAN_REGISTRY_API_KEY="$MACVLAN_REGISTRY_API_KEY" ./macvlan-registry describe
env -i PATH="$PATH" MACVLAN_REGISTRY_URL=https://macvlan.example.org \
  MACVLAN_REGISTRY_API_KEY="$MACVLAN_REGISTRY_API_KEY" ./macvlan-registry health
echo $?   # 0 ok, 1 failed (reason on stderr), 2 not configured, 64 unknown action
```

`issue` creates a real lease (and a user, if the member is new). Only run it
by hand with the person's agreement, then `revoke` the lease it made:

```bash
echo '{"request_id":"manual-test-1","label":"test","member":{"email":"someone@example.org"}}' \
  | env -i PATH="$PATH" MACVLAN_REGISTRY_URL=... MACVLAN_REGISTRY_API_KEY="$MACVLAN_REGISTRY_API_KEY" ./macvlan-registry issue
echo '{"external_id":"<id from issue>","reason":"revoked_by_admin"}' | env -i ... ./macvlan-registry revoke
```

## What the actions do in the registry

| Action | Effect |
|---|---|
| `issue` | Finds the member by email, then username; creates them if new; leases the next free address. `external_id` is the lease id. The same `request_id` returns the same lease |
| `revoke` | **Expires** the lease; the address stays reserved for the grace period. An unknown lease succeeds |
| `pause` / `resume` | Pauses or resumes the lease (unknown lease: failure) |
| `health` | Healthy while at least one address is free |

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| "Not configured (exit 2)" | `MACVLAN_REGISTRY_URL` or `MACVLAN_REGISTRY_API_KEY` is empty in the provider's environment |
| stderr mentions `unauthorized` | Key wrong, revoked or expired. Make a new admin key and save it in the provider |
| stderr mentions `forbidden` | The key's owner is not an admin |
| Unhealthy: "0 of N addresses free" | Pool full. Admins expire or delete leases, or widen `MACVLAN_RANGE_*` |
| `issue` fails with `pool_exhausted` | Same as above |
| curl exit 6 or 7 | DNS or connection failure from the MemberZone host to `MACVLAN_REGISTRY_URL` |
| curl exit 28 | Timed out; check the registry is up (`GET /up`) or raise `MACVLAN_REGISTRY_TIMEOUT` (stay under 15 for health) |
| curl exit 60 | TLS certificate not trusted by the MemberZone container |
| "curl is not installed" | Install curl in the MemberZone image |
| Schema refresh fails | Run `describe` by hand; the file must be executable with its `#!/bin/sh` line intact |

MemberZone keeps each run's stderr on the provider page with secrets blanked;
the script never prints the key.

## Things to tell people

- MemberZone's **Replace** issues a new lease and revokes the old one, so the
  member gets a different address. To keep an address, renew it in the
  registry instead.
- MemberZone does not see renewals made in the registry; its expiry date for
  the credential goes stale. The registry's date is the real one.
- A member created by MemberZone is linked to their Authentik account by
  email the first time they sign in to the registry.
