# Instructions for AI assistants

Follow https://github.com/romkey/rails-ai-rules/blob/main/RULES.md.
Follows rails-ai-rules v0.1.0. When re-scanning, apply the entries in
its UPGRADING.md newer than that, then update this line.

Read docs/overview.md first. `main` is protected: work on a branch and
open a pull request; the `ci` check must pass before it can merge.

<!-- Project-specific notes go below. -->

- Every controller lookup goes through `visible_leases` / `visible_api_keys`
  (`app/controllers/concerns/authorization.rb`). A plain `Lease.find` in a
  controller lets users reach other people's leases.
- Lease state is derived, never stored. Don't add a `state` column or a job
  that flips it.
- Addresses come only from `Leases::Allocator`, which holds the advisory lock.
- The MemberZone script's `describe` fields must equal `MemberZone::Issue::FIELDS`;
  a test checks it.
- `bin/rails test` runs the shell script against a live server, so the test
  image needs `sh` and `curl`.
