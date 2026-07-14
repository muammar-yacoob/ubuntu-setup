# Ubuntu Transition Kit — Muammar / SparkGames

One-shot setup for a fresh Ubuntu machine: fish + starship, full dev stack, Google Drive sync, OnlyOffice, Bitwarden, and auto-clone of your projects.

## What it installs
- **Shell:** fish (default) + fisher + starship + plugins (nvm, fzf, autopair, z) — mirrors your WSL setup
- **Dev:** build-essential, git, gh, Docker, fnm (Node LTS), Bun, Python, .NET SDK, openjdk-17, cmake, adb, ffmpeg, imagemagick, ripgrep/fd/fzf/bat/eza/jq, screen, zsh
- **AI/CLI:** Claude Desktop (official Linux beta), Claude Code, Gemini CLI, plus your npm globals (playwright-mcp, chrome-devtools-mcp, vercel, stripe, neonctl, ngrok, pm2, task-master-ai, qstash-cli)
- **Apps:** VS Code, Google Chrome, Bitwarden, OnlyOffice
- **Cloud:** Insync (Google Drive GUI mirror) — or rclone if you flip `GDRIVE_TOOL="rclone"` in `setup.sh`
- **Projects:** clones your 10 active repos into `~/projects` (edit `repos.txt`)

## Files in this kit
| File | Purpose |
|---|---|
| `setup.sh` | main installer (run on new Ubuntu) |
| `backup-secrets.sh` | **run in WSL BEFORE wiping** — encrypts your .env files + tokens |
| `restore-secrets.sh` | run on new Ubuntu after setup.sh — restores them |
| `config.fish` / `starship.toml` | shell + prompt config |
| `repos.txt` | projects to auto-clone |

## Before you wipe Windows (do these first)
1. ✅ Google Drive tray icon says **"up to date"** (Dox + SparkGames fully mirrored)
2. ✅ All git repos pushed; agent memory pushed (done)
3. **Run `bash backup-secrets.sh` in WSL** → encrypts your 27 `.env` files + tokens → copy the `.gpg` file to Google Drive (these are gitignored, GitHub does NOT have them)
4. Export **Chrome passwords → Bitwarden**, then delete the CSV
5. Note anything license-bound (Windows key, app licences) — jot into Bitwarden
6. Create Ubuntu USB: download **Ubuntu LTS** ISO → flash with **Ventoy** or **Rufus**
7. This `ubuntu-setup` folder is already in Google Drive ✓

## Install steps (on the new Ubuntu)
```bash
# get the kit (from Drive web, or clone if you pushed it to GitHub)
cd ~ && git clone https://github.com/muammar-yacoob/ubuntu-setup.git
cd ubuntu-setup
bash setup.sh
```
Then reboot and:
1. `gh auth login` — uploads your SSH key to GitHub (enables repo clones)
2. `bash restore-secrets.sh ~/secrets-backup-*.tar.gz.gpg` — puts your `.env` files + tokens back
3. Open **Insync** → sign in → re-mirror **Dox** and **SparkGames** back down
4. Open **Claude Desktop** and **Bitwarden** → sign in
5. Log out/in once (fish + docker group activate)

## Keep Drive clean (never re-bloat)
The #1 rule that fixes it permanently:
- **Keep code repos in `~/projects`, NOT inside any Drive-synced folder.** Then Drive never sees a single `.git`/`Library` file. Clone with the setup script; sync only *documents* to Drive.
- If you do sync a folder that contains code, use the exclude filter so junk never uploads:
  - **rclone:** `rclone bisync ~/DriveSync gdrive: --filter-from ~/ubuntu-setup/drive-sync-excludes.txt`
  - **Insync:** copy the patterns from `drive-sync-excludes.txt` into Preferences → Ignore rules.

## Notes
- Script is **idempotent** — safe to re-run; it skips what's already installed.
- Insync is ~£30 one-off. For free, set `GDRIVE_TOOL="rclone"` (CLI, `rclone bisync`).
- Nerd-font glyphs in the prompt: install a Nerd Font and set it in your terminal profile if icons look off.
