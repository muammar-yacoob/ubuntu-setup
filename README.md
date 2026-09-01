# Windows → Ubuntu Transition Kit

Move a working dev machine off Windows (or WSL) onto a clean Ubuntu install, without
losing anything. One script proves you're safe to wipe, one script rebuilds the machine,
one script tells you what landed.

The hard part of this migration isn't installing packages. It's the stuff that lives
**only** on the old disk: `.env` files that are gitignored, repos with no remote,
stashes that `git push` silently ignores, and loose scripts in your home directory.
This kit is built around that problem.

---

## The three phases

| Phase | Where | Script |
|---|---|---|
| 0. Snapshot your desktop settings | old machine | `capture.sh` |
| 1. Prove you're safe to wipe | old machine | `preflight.sh` |
| 2. Rebuild the machine | new Ubuntu | `setup.sh` |
| 3. Put the settings back | new Ubuntu | `restore-desktop.sh` |
| 4. Confirm what landed | new Ubuntu | `doctor.sh` |

---

## Phase 1 — on the OLD machine

```bash
bash backup-secrets.sh     # encrypt every .env + token into one .gpg file
bash preflight.sh          # read-only audit; prints GO or NO-GO
```

`preflight.sh` changes nothing. It walks every git repo you own and flags:

- **repos with no remote** — history that exists only on this disk
- **unpushed commits** and **stashes** (`git push` does not push stashes)
- **uncommitted files**
- **loose scripts in `~`** that belong to no repo
- whether your secrets bundle **exists, is recent, and is a plausible size**
- whether a copy of it exists **off this machine**

It exits non-zero on any blocker. Do not wipe until it says GO.

Then, manually: cloud drive says "up to date", browser passwords exported to a
password manager, licence keys noted.

### Making the USB

Download the Ubuntu LTS Desktop ISO, flash with [Rufus](https://rufus.ie) (simplest)
or [Ventoy](https://ventoy.net) (stick stays reusable). 8GB minimum.

**Do not format the stick yourself.** Both tools wipe and format it for you; formatting
first is a wasted step. In Rufus: partition scheme **GPT**, target **UEFI (non CSM)**.

Verify the download before you trust it:
```bash
sha256sum ubuntu-*-desktop-amd64.iso   # compare against the SHA256SUMS on the mirror
```

---

## Phase 2 — on the NEW Ubuntu

```bash
sudo apt update && sudo apt install -y gh && gh auth login
git clone https://github.com/<you>/ubuntu-setup.git && cd ubuntu-setup
bash setup.sh
```

`gh auth login` comes **first**. If the kit repo is private you can't clone it otherwise,
and every project clone later depends on that auth too.

Then restore your secrets. **Name the file explicitly — never use a wildcard:**
```bash
bash restore-secrets.sh ~/Downloads/secrets-backup-20260721-verified38.tar.gz.gpg
bash doctor.sh
```

A glob like `secrets-backup-*.tar.gz.gpg` expands **alphabetically**, so if you keep
more than one backup it resolves to the *oldest*, and you would silently restore
stale secrets with no error. The script now refuses more than one argument, but type
the full name anyway. It ends by printing how many `.env` files it restored — check
that number is the one you expect.

Reboot, then log out and back in once so fish and the docker group take effect.
Set your terminal font to a **Nerd Font** or the prompt renders as boxes.

### Bringing your Claude Code conversations across

Claude Code transcripts are **local files**. They do not sync with your account, so an
in-progress conversation stays on the old disk unless you carry it over. Copy
`~/.claude/projects` off the old machine (it went to Google Drive in this kit's case),
then:

```bash
bash restore-sessions.sh ~/gdrive/claude-sessions-YYYYMMDD
claude --resume        # run from $HOME; pick the conversation from the list
```

Each conversation lives in a folder named after the directory it ran in, with every
non-alphanumeric character turned into a dash — so a chat from `C:\Users\you` sits in
`C--Users-you`, which Ubuntu will never look at. `restore-sessions.sh` renames those to
their Linux equivalents, keeps sub-agent transcripts nested, and never overwrites a
conversation already on the machine.

---

## What `setup.sh` installs

- **Shell** — fish (default) + fisher + starship, with fzf / autopair / z
- **Dev** — build-essential, git, gh, Docker, fnm (Node LTS), Bun, Python, .NET, JDK 17, cmake, adb, ffmpeg, imagemagick, ripgrep, fd, bat, eza, jq
- **AI CLIs** — Claude Code, Claude Desktop (official Linux beta), Gemini CLI, plus MCP servers
- **Apps** — VS Code, Chrome, Bitwarden, OnlyOffice
- **GPU** — `mesa-va-drivers` for hardware video encode/decode (AMD/Intel iGPU)
- **Cloud** — rclone (free CLI, default). Set `GDRIVE_TOOL="insync"` for the paid GUI mirror instead
- **Safety** — a global pre-commit hook that refuses to commit `.env` files, private keys, or anything matching a live API-key pattern
- **Projects** — clones your repos into `~/projects`

Idempotent. Safe to re-run; it skips what's already there.

---

## Choosing which repos get cloned

Set `REPOS_MODE` at the top of `setup.sh`:

| Mode | Behaviour |
|---|---|
| `auto-recent` | *(default)* every repo you pushed to in the last `REPOS_DAYS` days |
| `auto-all` | every non-archived repo you own |
| `file` | only what's listed in `repos.txt` |

Auto-discovery uses `gh repo list`, so you never maintain a list by hand and no repo
names are committed to this kit. Explicit entries in `repos.txt` are always added on
top of whatever discovery finds.

`repos.txt` takes an optional second column to rename the local folder, for when a repo
name drifted from the folder name you think in:

```
git@github.com:you/Cleaner.git    KLean
```

---

## Desktop settings (`capture.sh` ↔ `restore-desktop.sh`)

`setup.sh` installs software. These two carry the **settings** — keybindings, theme,
the whole screenshot stack, autostart entries, user timers, and the hand-written
scripts in `~/bin` that belong to no repo and would otherwise die with the disk.

```bash
bash capture.sh          # dump this machine's state into the repo
git commit -am "sync settings" && git push
```

Run it on the old machine before wiping, and again whenever you change a setting worth
keeping. On the new machine, after `setup.sh`:

```bash
bash restore-desktop.sh
```

It installs the scripts, drops the shell extensions in and compiles their gschemas,
restores autostart + systemd user timers, installs the flatpaks, then `dconf load`s the
settings **last** — so `enabled-extensions` resolves to extensions that already exist.
Log out and back in afterwards.

**The dconf dump is filtered before it is committed.** A raw `dconf dump /` carries
gsconnect's device certificates, Evolution's cached calendar bodies, per-app notification
grants and file-chooser history. `capture.sh` drops all of it; what lands in
`desktop/dconf.ini` is settings only.

`packages/*.txt` are inventories — apt-manual, snaps, flatpaks, npm globals, extensions.
Neither script installs from `apt-manual.txt` blindly; it is there to diff against.
`desktop/dotfiles/` is a snapshot of the live `config.fish` for the same reason — the
`config.fish` at the repo root stays the curated installer input, and drift shows up as:

```bash
diff desktop/dotfiles/config.fish config.fish
```

`desktop/qt/` is the exception — it *is* applied. See below.

`desktop/dotfiles/claude/` is the non-secret half of the Claude Code config —
`settings.json`, `settings.local.json`, `plugins/known_marketplaces.json`.
It **is** applied by `restore-desktop.sh`. The secret half — `~/.claude.json`
(MCP server tokens) and `~/.claude/.credentials.json` (OAuth) — goes through
`backup-secrets.sh`'s encrypted bundle instead, never plaintext into git.
`~/.claude/agents/*` are symlinks into the `spark-agents` repo, already
version controlled there, so nothing to capture.

### Dark theme for KDE apps on GNOME

Kirigami apps — `kdeconnect-sms` above all — ignore the GTK palette and render
bright white on a fully dark GNOME. Setting `QT_QPA_PLATFORMTHEME=gtk3` alone does
not fix it: the QtQuick side never reads that palette. Two files do:

| File | Job |
|---|---|
| `~/.config/kdeglobals` | the BreezeDark colours themselves |
| `~/.config/environment.d/qt-theme.conf` | `QT_QUICK_CONTROLS_STYLE=org.kde.desktop`, the style that reads them |

`restore-desktop.sh` installs both from `desktop/qt/`. Takes effect at next login;
to test in the current session:

```bash
QT_QUICK_CONTROLS_STYLE=org.kde.desktop kdeconnect-sms
```

### The screenshot stack

| Key | Does |
|---|---|
| `Super`+`S` | **QuickCap** menu → Screenshot (S) · OCR (O) · GIF (G) |
| `Print` | GNOME's native region/window screenshot UI |
| `Alt`+`Print` | screenshot the focused window |
| `Ctrl`+`Shift`+`Alt`+`R` | screen recorder |
| `Super`+`V` | CopyQ clipboard history |

QuickCap (`gnome-extensions/quickcap@spark/`) is a GNOME 50 shell extension written for
this machine, so this repo is the only copy of it. Two things it works around:

- It calls `Main.screenshotUI.open()` **in-process** rather than going through the
  portal, which is what avoids a permission prompt on every capture.
- OCR chains through `bin/ocrclip`, which watches the clipboard for a new image and
  pipes it to the `tesseract` inside Frog's flatpak. Frog's own
  `--extract_to_clipboard` leaves the raw PNG on the clipboard under Wayland, so
  driving Frog directly does not work.

GIF capture hands off to Kooha. Both flatpaks are in `packages/flatpaks.txt`, so
`restore-desktop.sh` installs them before the keybindings start pointing at them.

`bin/screenshot` + `bin/screenshot.js` are unrelated to any of that — that pair is a
Playwright web-page screenshotter for store assets, and `bin/screenshot-all` shoots every
product site in one run. They need `cd ~/scripts && npm i playwright` first.

> Two dead custom keybindings survive in the dump: `custom0` (Frog OCR, `Super`+`Shift`+`T`)
> and `custom2` (Kooha, `Super`+`Shift`+`G`) are defined but missing from the active
> `custom-keybindings` list, so GNOME ignores them — QuickCap replaced both. Delete them
> from `desktop/dconf.ini` if you want them gone for good.

---

## Keeping cloud storage clean

The one rule that fixes this permanently:

> **Keep code repos in `~/projects`, never inside a synced folder.**

Then your cloud drive never sees a single `.git` object or `node_modules`. Sync
documents, not code. If you must sync a folder containing code, use the filter:

```bash
rclone bisync ~/DriveSync gdrive: --filter-from drive-sync-excludes.txt
```
For Insync, paste the same patterns into Preferences → Ignore rules.

---

## Files

| File | Purpose |
|---|---|
| `preflight.sh` | **old machine** — read-only GO/NO-GO audit before wiping |
| `backup-secrets.sh` | **old machine** — encrypt all `.env` + tokens into one `.gpg` |
| `capture.sh` | **old machine** — dump desktop settings, extensions, scripts into this repo |
| `setup.sh` | **new machine** — the installer |
| `restore-secrets.sh` | **new machine** — put `.env` files back (pass ONE file, no wildcard) |
| `restore-sessions.sh` | **new machine** — bring Claude Code conversations across and rename their folders |
| `restore-desktop.sh` | **new machine** — replay the captured settings (run after `setup.sh`) |
| `doctor.sh` | **new machine** — verify what installed |
| `config.fish`, `starship.toml` | shell + prompt config |
| `desktop/` | captured dconf, autostart entries, systemd user units, dotfile snapshot |
| `gnome-extensions/` | vendored shell extensions — QuickCap lives nowhere else |
| `bin/` | hand-written scripts from `~/bin` (+ `screenshot.js` from `~/scripts`) |
| `local-bin/` | hand-written scripts from `~/.local/bin` (auto-detected by `file`, installed binaries/symlinks skipped) |
| `packages/` | inventories: apt-manual, snaps, flatpaks, npm globals, extensions |
| `repos.txt` | optional explicit repo list |
| `drive-sync-excludes.txt` | ignore patterns for rclone / Insync |
| `githooks/pre-commit` | blocks commits containing secrets; installed globally by `setup.sh` |

---

## Gotchas this kit already handles

Each of these cost real time before it was fixed:

- **`dconf dump /` is not safe to commit** — it carries gsconnect's device certificates, Evolution's cached calendar bodies, per-app notification grants and file-chooser history alongside the settings you actually want. `capture.sh` filters those paths out before writing `desktop/dconf.ini`.
- **A restored shell extension that refuses to enable** — extensions ship their settings schema as XML, but GNOME reads the compiled `gschemas.compiled`. Copying the folder across is not enough; `restore-desktop.sh` runs `glib-compile-schemas` on each one. It also loads dconf *last*, because `enabled-extensions` naming an extension that isn't on disk yet is silently dropped.
- **gpg "Inappropriate ioctl for device"** — no TTY for the passphrase prompt. **Both** `backup-secrets.sh` and `restore-secrets.sh` export `GPG_TTY`, launch the agent, and fall back to loopback pinentry. (The restore script was missed the first time round and would have failed identically on the new machine.)
- **A wildcard restoring the WRONG backup** — `secrets-backup-*.tar.gz.gpg` expands alphabetically, so with more than one backup present `$1` is the *oldest*. That restores stale secrets silently, with no error. `restore-secrets.sh` now refuses to run with more than one argument, and aborts if nothing decrypted rather than reporting success on an empty archive.
- **Backups that look fine but aren't** — the tarball is written to a file before encrypting, never piped into gpg's stdin, and the script then decrypts its own output and counts the files before reporting success.
- **npm globals silently skipped** — `fnm env` was evaluated before the Node install, so `npm` wasn't on `PATH` and every global CLI vanished with no error. Now re-evaluated after install, and it warns loudly.
- **Clones failing on a fresh machine** — `gh auth login` now runs before the clone step, not after.
- **Third-party PPAs with no build for a new LTS** — distro packages first, PPA only as fallback.
- **Vendor apt repos lagging a new LTS codename** — falls back to the previous LTS suite.
- **`wsl` command not found** — you're already inside WSL. Windows interop is off.
- **`sudo mount` hanging** — mounting a Windows drive inside WSL needs an interactive sudo prompt; do the copy from Windows instead.
- **Claude Code conversations vanishing on the new machine** — transcripts are local `.jsonl` files, not account-synced, and their folder is named after the old working directory. Copying them across is not enough; the folder has to be renamed or `--resume` shows an empty list. `restore-sessions.sh` does both.
- **`rclone config` asking more than you expected** — the interview includes `service_account_file`, an advanced-config question and a Team Drive question that short guides tend to omit. Full table above, or skip it entirely with `rclone config create gdrive drive scope=drive`.

---

## After setup: connect Google Drive

**One-liner (skips the whole interview):**
```bash
rclone config create gdrive drive scope=drive
```
That creates the remote and jumps straight to browser authorisation.

**Or interactively**, `rclone config` asks these in order:

| Prompt | Answer |
|---|---|
| `e/n/d/r/c/s/q>` | `n` (new remote) |
| `name>` | `gdrive` |
| `Storage>` | `drive` |
| `client_id>` | Enter (blank) |
| `client_secret>` | Enter (blank) |
| `scope>` | `1` (full access) |
| `service_account_file>` | Enter (blank) |
| `Edit advanced config?` | `n` |
| `Use web browser to automatically authenticate?` | `y` — browser opens, sign in, allow |
| `Configure this as a Shared Drive (Team Drive)?` | `n` |
| `Keep this "gdrive" remote?` | `y` |
| `e/n/d/r/c/s/q>` | `q` (quit) |

Anything not listed: press Enter for the default.

**Then sync:**
```bash
rclone bisync ~/DriveSync gdrive: --resync --filter-from ~/ubuntu-setup/drive-sync-excludes.txt
```
`--resync` is needed on the **first** run only; drop it every time afterwards, since it
overwrites rather than merges.

For occasional access with no local copies at all, Ubuntu's Settings → Online Accounts →
Google mounts Drive in Files with nothing to install.

## Licence

MIT. Fork it, strip `repos.txt`, make it yours.
