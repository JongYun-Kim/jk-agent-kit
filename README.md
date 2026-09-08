# jk-agent-kit

Personal Claude Code assets, packaged so a fresh machine or container can pull
them from GitHub and apply them in one command.

## Quick start

```bash
git clone git@github.com:JongYun-Kim/jk-agent-kit.git ~/jk-agent-kit
cd ~/jk-agent-kit
./install.sh statusline
```

Then restart Claude Code.

On a container without an SSH key, clone over HTTPS instead:

```bash
git clone https://github.com/JongYun-Kim/jk-agent-kit.git ~/jk-agent-kit
```

## install.sh

```
./install.sh                     list components
./install.sh statusline          install one component
./install.sh --all               install everything
./install.sh statusline --short  component-specific option
./install.sh statusline --link   symlink instead of copy
```

**copy (default)** — files are copied into `~/.claude/`. The install survives
this repo being deleted, which is what a container wants.

**`--link`** — `~/.claude/<component>` becomes a symlink into this repo, so
`git pull` takes effect with no reinstall. For a machine where you actually edit
these files. An existing real directory is moved aside to `.bak` first.

`settings.json` is **merged, not overwritten**: only the keys a component owns
are set, everything else on that machine is left alone, and the previous file is
saved as `settings.json.bak`. Installing is safe to repeat.

`CLAUDE_HOME` overrides the `~/.claude` target, which is useful for a dry run:

```bash
CLAUDE_HOME=/tmp/try ./install.sh --all
```

## Layout

`claude/` mirrors `~/.claude/` one-for-one — a path in the repo is the same path
under `~/.claude/` after install.

```
claude/
  statusline/     # status line scripts + ctx/sid helpers
settings/
  statusline.json # settings.json fragment merged by the installer
install.sh
```

## Components

| component | installs to | what it is |
|---|---|---|
| `statusline` | `~/.claude/statusline/` | 4- or 2-line status line (git, model, context, GPU, training runs) plus `ctx.sh` / `sid.sh` helpers — see [its README](claude/statusline/README.md) |

Requires `python3` on the target machine; the installer checks for it.

## Adding a component

1. Put its files under `claude/<name>/`, matching where they belong in `~/.claude/`.
2. If it needs settings, add `settings/<name>.json` with only the keys it owns.
3. Add `<name>` to `COMPONENTS` and a `case` branch in `install.sh`.
4. Add a row to the table above.

Edit files here in the repo rather than in `~/.claude/` — under copy mode the
next install overwrites the installed copy.
