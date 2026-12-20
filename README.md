# jk-agent-kit

Personal Claude Code assets, packaged so a fresh machine or container can pull
them from GitHub and apply them in one command.

## Quick start

```bash
git clone git@github.com:JongYun-Kim/jk-agent-kit.git ~/jk-agent-kit
cd ~/jk-agent-kit
./install.sh --all
```

Then restart Claude Code.

On a container without an SSH key, clone over HTTPS instead:

```bash
git clone https://github.com/JongYun-Kim/jk-agent-kit.git ~/jk-agent-kit
```

## install.sh

```
./install.sh                         list components
./install.sh statusline              install one component
./install.sh statusline attribution  install several
./install.sh --all                   install everything
./install.sh statusline --short      component-specific option
./install.sh statusline --link       symlink instead of copy
```

**copy (default)** — files are copied into `~/.claude/`. The install survives
this repo being deleted, which is what a container wants.

**`--link`** — `~/.claude/<component>` becomes a symlink into this repo, so
`git pull` takes effect with no reinstall. For a machine where you actually edit
these files. An existing real directory is moved aside to `.bak` first.

Two consequences worth knowing: the clone has to stay where it is, because
moving or deleting it leaves a dangling link and the status line silently stops
rendering; and editing a file through `~/.claude/statusline/` is editing the
repo, so the change shows up in `git status`. Switching back with a plain
`./install.sh statusline` replaces the symlink with a real copied directory.

`settings.json` is **merged, not overwritten**: only the keys a component owns
are set, and everything else on that machine is left alone. The file is backed
up to `settings.json.bak` once per run — before any component touches it, so the
backup is the true original even with `--all`. A `settings.json` that is not
valid JSON aborts the run untouched. Installing is safe to repeat.

`settings.json.bak` holds the state from just before the **most recent** run,
which is what you want to undo that run — but it means a second run overwrites
it. To keep the pre-kit original, copy it somewhere after the first install.

`CLAUDE_HOME` overrides the `~/.claude` target, which is useful for a dry run:

```bash
CLAUDE_HOME=/tmp/try ./install.sh --all
```

## Layout

`claude/` mirrors `~/.claude/` one-for-one — a path in the repo is the same path
under `~/.claude/` after install.

```
claude/
  statusline/        # status line scripts + context-length helpers (ctx*.sh)
  probe/             # one-line session probes: cache.sh, sid.sh
settings/            # settings.json fragments merged by the installer
  statusline.json
  attribution.json
install.sh
```

## Components

| component | installs to | what it is |
|---|---|---|
| `statusline` | `~/.claude/statusline/` + `statusLine` key | 4- or 2-line status line (git, model, context, GPU, training runs) plus the context-length helpers `ctx.sh` (main session) and `ctx_agents.sh` / `ctx_self.sh` (subagents), all read from the transcript — see [its README](claude/statusline/README.md) |
| `probe` | `~/.claude/probe/` only | one-line `key=value` probes Claude can read mid-session: `cache.sh` (is the prompt cache still warm) and `sid.sh` (session id) — see [its README](claude/probe/README.md) |
| `attribution` | `attribution` key only | strips Claude attribution from git commits and PRs — no `Co-Authored-By` trailer, no generated-with line, no session URL |

Requires `python3` on the target machine; the installer checks for it.

A component can be files, settings, or both. `attribution` is settings-only, so
it has no directory under `claude/`; `probe` is files-only, so it touches no
`settings.json` key.

`sid.sh` moved from `statusline/` to `probe/`. On a machine installed before the
move, `./install.sh statusline probe` puts it in the new place and clears the
stale copy from the old one — copy mode overwrites but never deletes, so only
the installer knows to remove it.

## Adding a component

1. If it has files, put them under `claude/<name>/`, matching where they belong
   in `~/.claude/`. Settings-only components skip this.
2. If it needs settings, add `settings/<name>.json` holding only the keys it
   owns — never a whole settings.json, or installing it would wipe the rest.
3. Add `<name>` to `COMPONENTS` and a `case` branch in `install.sh`.
4. Add a row to the table above.

Edit files here in the repo rather than in `~/.claude/` — under copy mode the
next install overwrites the installed copy.
