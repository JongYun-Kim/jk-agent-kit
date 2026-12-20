#!/usr/bin/env python3
"""Subagent context lengths, read from the subagent transcripts that Claude Code
appends to while the agents run. Backend for ctx_agents.sh and ctx_self.sh.

context = input + cache_read + cache_creation + output of the agent's last
recorded API call (the same quantity as the harness <subagent_tokens>). A call
is recorded only after its tool calls finish, so for a running agent the value
is the previous call's (a lower bound). Nested agents are separate files and
are never summed into their parent.

  ctx_sub.py agents [--running]   one line per subagent of this session
  ctx_sub.py self TAG             the one subagent whose prompt contains TAG
"""
import datetime
import glob
import json
import os
import sys


def session_dirs():
    sid = os.environ.get("CLAUDE_CODE_SESSION_ID", "")
    if not sid:
        return None
    cfg = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    return glob.glob(os.path.join(cfg, "projects", "*", sid, "subagents"))


def records(path):
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            try:
                yield json.loads(line)
            except ValueError:
                continue  # a line still being appended


def age_s(ts):
    if not ts:
        return "na"
    t = datetime.datetime.fromisoformat(ts.replace("Z", "+00:00"))
    return int((datetime.datetime.now(datetime.timezone.utc) - t).total_seconds())


def scan(path):
    """Last recorded context, number of API calls, first prompt text."""
    ids, last, last_ts, prompt = set(), None, None, None
    for rec in records(path):
        typ = rec.get("type")
        if prompt is None and typ == "user":
            c = (rec.get("message") or {}).get("content")
            if isinstance(c, list):
                c = " ".join(x.get("text", "") for x in c if isinstance(x, dict))
            prompt = c or ""
        if typ != "assistant":
            continue
        msg = rec.get("message") or {}
        u, mid = msg.get("usage"), msg.get("id")
        if not u or not mid:
            continue
        ids.add(mid)
        last, last_ts = u, rec.get("timestamp")
    ctx = "na"
    if last:
        ctx = sum(last.get(k, 0) or 0 for k in (
            "input_tokens", "cache_read_input_tokens",
            "cache_creation_input_tokens", "output_tokens"))
    return {"context": ctx, "calls": len(ids), "age_s": age_s(last_ts),
            "prompt": prompt or ""}


def meta(path):
    try:
        return json.load(open(path[: -len(".jsonl")] + ".meta.json"))
    except (OSError, ValueError):
        return {}


def agent_id(path):
    return os.path.basename(path)[len("agent-"): -len(".jsonl")]


def main(argv):
    dirs = session_dirs()
    if dirs is None:
        print("context=na reason=no_session")
        return 1
    files = [f for d in dirs for f in glob.glob(os.path.join(d, "agent-*.jsonl"))]
    files.sort(key=os.path.getctime)
    cmd = argv[1] if len(argv) > 1 else "agents"

    if cmd == "agents":
        running_only = "--running" in argv[2:]
        now = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        rows = []
        for f in files:
            m = meta(f)
            fin = 1 if m.get("finished") else 0
            if running_only and fin:
                continue
            rows.append((f, m, fin))
        # agents= counts the lines that follow (with --running: running ones only)
        print(f"now={now} agents={len(rows)}")
        for f, m, fin in rows:
            s = scan(f)
            desc = (m.get("description") or "").replace('"', "'")
            print(f"agent={agent_id(f)} depth={m.get('spawnDepth', 'na')} "
                  f"parent={m.get('parentAgentId', 'main')} context={s['context']} "
                  f"calls={s['calls']} age_s={s['age_s']} finished={fin} "
                  f"model={m.get('model', 'na')} desc=\"{desc}\"")
        return 0

    if cmd == "self":
        if len(argv) < 3 or not argv[2]:
            print("context=na reason=no_tag")
            return 2
        tag = argv[2]
        hits = [(f, s) for f in files for s in [scan(f)] if tag in s["prompt"]]
        if len(hits) != 1:
            print(f"context=na reason={'no_match' if not hits else 'ambiguous'} n={len(hits)}")
            return 1
        f, s = hits[0]
        print(f"context={s['context']} agent={agent_id(f)} "
              f"depth={meta(f).get('spawnDepth', 'na')} calls={s['calls']} "
              f"age_s={s['age_s']} note=last_recorded_call")
        return 0

    print(f"context=na reason=bad_arg:{cmd}")
    return 2


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except BrokenPipeError:  # output piped into head etc.
        sys.exit(0)
