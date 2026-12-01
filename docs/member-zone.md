# MemberZone

[MemberZone](https://github.com/pdxhackerspace/member-zone)'s credential
manager can hand members a MACVLAN address. MemberZone runs a small program
per provider; this repository ships one,
[`scripts/member-zone/macvlan-registry`](../scripts/member-zone/macvlan-registry),
a POSIX `sh` script that needs only `curl` (present in MemberZone's image).

## Set it up

1. In the registry, sign in as an admin and create an API key for an admin
   user (**API keys → New API key**). Name it `memberzone`. It must belong to
   an admin, because MemberZone issues leases for any member.
2. Copy the script into MemberZone's credential script directory
   (`ACCESS_SCRIPTS_DIR/credential/` on the server, or `scripts/credential/`
   in its image) and make it executable:
   ```bash
   install -m 755 scripts/member-zone/macvlan-registry "$ACCESS_SCRIPTS_DIR/credential/"
   ```
3. In MemberZone, **Settings → Credential providers → New**: choose the
   program `macvlan-registry`, no arguments, and the environment:
   ```
   MACVLAN_REGISTRY_URL=https://macvlan.example.org
   MACVLAN_REGISTRY_API_KEY=<the key from step 1>
   ```
   Then **Refresh schema**. The provider should describe itself as
   "MACVLAN address" and report healthy.

## What each action does

| MemberZone action | Registry |
|---|---|
| `describe` | Answered by the script itself: fields `ipv4_address`, `mac_address`, `network`, none secret |
| `health` | Healthy while the pool has a free address; the message says how many |
| `issue` | Finds the member by email, then username, creating them if new, and leases the next free address for `LEASE_DEFAULT_MONTHS`. `external_id` is the lease id. Retrying with the same `request_id` returns the same lease |
| `revoke` | Expires the lease. The address stays reserved for `LEASE_REUSE_GRACE_DAYS`, in case a container is still using it. Already gone is success |
| `pause`, `resume` | Pause or resume the lease |

A member MemberZone created is linked to their Authentik account by email
when they first sign in to the registry, and then sees their leases there.

## Things to know

- **Expiry.** MemberZone shows the lease's expiry and marks the credential
  expired when it passes; it does not call `revoke`. The registry keeps its
  own dates. Members or admins renew in the registry (web UI or API), which
  MemberZone does not see; its copy of the date goes stale.
- **Replace** in MemberZone issues a new lease and revokes the old one, so the
  member gets a **different** address. To keep the address, renew it instead.
- **Limits.** `LEASE_MAX_PER_USER` does not apply to MemberZone; set MemberZone's
  own *most per member* on the provider.

## Exit codes

`0` success; `1` the registry refused or could not be reached (the reason is on
stderr, without the key); `2` `MACVLAN_REGISTRY_URL` or
`MACVLAN_REGISTRY_API_KEY` is unset, which MemberZone shows as "not
configured"; `64` unknown action. Requests time out after
`MACVLAN_REGISTRY_TIMEOUT` seconds (default 20).

The API key is handed to `curl` in a private temporary file, never on its
command line, so it does not show in the process list.
