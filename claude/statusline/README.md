# Claude Code status line + helpers

Three standalone files, installed to `~/.claude/statusline/`. Install them with
the kit's installer from the repo root:

```bash
./install.sh statusline          # 4-line status line
./install.sh statusline --short  # 2-line version
```

That copies this directory to `~/.claude/statusline/` and points
`~/.claude/settings.json` at the chosen script:

```json
"statusLine": { "type": "command", "command": "python3 ~/.claude/statusline/statusline-long.sh" }
```

To wire it by hand instead, copy the files anywhere and set that `command` to
wherever you put them — the scripts reference no sibling paths, so any location
works.

| file | what it does |
|---|---|
| `statusline-long.sh`  | 4-line status line: git / model / session / training |
| `statusline-short.sh` | 2-line compact version of the same |
| `ctx.sh`              | prints this session's context length for Claude to read (from the transcript) |
| `ctx_agents.sh`       | context length of every subagent of this session (run by the main session) |
| `ctx_self.sh`         | context length of the calling subagent (`ctx_self.sh TAG`) |
| `ctx_sub.py`          | backend of `ctx_agents.sh` / `ctx_self.sh` |

Both status line scripts also write `<scratchpad>/context.json` on every render.
`ctx.sh` does not depend on it: it reads the session transcript under
`~/.claude/projects/`, so it also works with no status line, or when the harness
passes no `scratchpad_dir` to the status line. It and the `ctx_*` helpers stay in
this directory so their installed paths do not change; `sid.sh` and `cache.sh`
are installed by the [`probe`](../probe/README.md) component. `sid.sh` used to
sit in this directory
— reinstalling `statusline` in copy mode deletes the stale copy.

The two `statusline-*.sh` files are Python despite the extension — the shebang
is `#!/usr/bin/env python3` and the settings entry names the path explicitly, so
the extension never has to be right.

## Requirements

- python3 (no third-party packages; `jq` is NOT needed)
- `git`, `find` — standard
- `nvidia-smi` optional: the GPU field degrades to `n/a` without it
- `curl` optional: only for the "is there a newer Claude Code" check, which is
  cached in `~/.claude/.latest-version` and refreshed at most once per 6h

## Per-machine tuning — normally none

Both settings adapt on their own; edit only to override.

**Git directory** — `GIT_BASE`, line 33 (long) / line 25 (short). Default
`"auto"`: the git fields describe the session's cwd while that is inside a repo,
and fall back to the project root once it wanders outside one. Set to
`"current"` or `"project"` to force either behaviour.

**Training artifacts** — no editing needed. Roots are discovered per render:
the project dir, then `$TUNE_RESULT_DIR`, `$RAY_RESULTS_DIR`, `$WANDB_DIR`,
`$MLFLOW_TRACKING_URI` when set, then `~/ray_results` and `<project>/wandb`.
Roots that do not exist are skipped, so unused entries cost nothing. To add a
non-standard directory, export it instead of editing:

```bash
export CLAUDE_STATUSLINE_ART_ROOTS=/data/runs:/mnt/exp
```

**Timezone** — the `ℹ️` clock uses the machine's local time, so a container fixed
to UTC shows UTC.

## Note

The two status line scripts are independent copies, not a shared library — a
change meant for both has to be made in both. Edit them here in the repo, not in
`~/.claude/`, or the next install overwrites your change.
