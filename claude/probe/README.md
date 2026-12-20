# Session probes

Small scripts that print one fact about the current session on one line, in
`key=value` form. They are written to be read by Claude mid-session — `! ~/.claude/probe/cache.sh`
— rather than by a person, so there is no prose in the output and no thousands
separators in the numbers. Install them with the kit's installer from the repo
root:

```bash
./install.sh probe
```

That copies this directory to `~/.claude/probe/`. Nothing is written to
`settings.json`: these are run on demand, not wired into the harness.

| file | what it prints |
|---|---|
| `cache.sh` | whether the prompt cache is still warm, and for how long |
| `sid.sh`   | the session id, copied via OSC 52 where the terminal allows it |

Every probe reads the session's own transcript under `~/.claude/projects/`, so
they work with no status line installed — that is the point of keeping them out
of the `statusline` component. The context-length helpers (`ctx.sh`,
`ctx_agents.sh`, `ctx_self.sh`) read the transcript too, but live in
`statusline` so their installed paths do not change.

## cache.sh

```
$ cache.sh
cache=warm ttl=1h age_s=26 left_s=3574

$ cache.sh -r
cache=warm ttl=1h age_s=26 left_s=3574 recache=62607
```

`left_s` is how long the entry survives with no further requests. It is a lower
bound: every cache hit renews the TTL, and the turn in flight is not in the
transcript yet. `recache` is what the next turn re-sends once the entry is gone,
which is the number worth knowing before switching models — a switch forfeits
the current cache and pays that as a cache write on the new one.

Subagent turns are skipped. They run against their own cache entry, on their
own TTL (`subagentPromptCacheTtl` in settings, separate from the main
conversation's), so they say nothing about whether the main thread is warm.

`ttl=unknown` means no request in the session has written to the cache yet —
read-only turns do not report which TTL they read against.

Inside Claude Code the session comes from `$CLAUDE_CODE_SESSION_ID`. From a
plain shell the newest transcript on the machine is used instead and the line
carries `src=transcript`, which is how you check whether a session you walked
away from is still warm.

For the same thing in prose, `/cost` prints a `Prompt cache (main):` line with
the hit ratio and, when there were misses, what invalidated the prefix.

## sid.sh

Prints the session id and copies it via OSC 52. Run from a plain shell to
actually copy — inside Claude Code the TUI captures the output and the escape
sequence never reaches the terminal, so it only prints.

## Requirements

python3, no third-party packages.
