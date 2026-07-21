# Workstation extras

Loose files that lived only in the Windows machine's WSL home directory and were
in no git repo. Collected 2026-07-21 during the migration to the GEEKOM A8, so
they survive abandoning that machine.

- `scripts/` - the `_*.sh` workflow helpers plus a few one-off setup scripts
- `gcp-killswitch/` - the GCP billing kill-switch runbook
- `openclaw/` - OpenClaw agent identity files (AGENTS/SOUL/IDENTITY/BOOTSTRAP/HEARTBEAT)

No secrets are committed here. `gcp-oauth.keys.json`, `.claude.json` and
`secrets-backup-*.tar.gz.gpg` were deliberately excluded and must be moved by
hand, outside git.
