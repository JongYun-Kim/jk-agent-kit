#!/bin/bash
# Context length for the current MAIN session, read from the session transcript
# instead of the status-line snapshot, so it also works in sessions with no
# status line or no scratchpad_dir (where a snapshot reader finds nothing).
# One machine-parseable line.
#
#   ctx.sh       -> context=61870 calls=12 age_s=5 model=claude-... source=transcript
#   failure      -> context=na reason=no_session|no_transcript|no_usage
#
# context = input + cache_read + cache_creation + output of the last RECORDED
# API call (the same quantity the status line shows). A call is written to the
# transcript only after it finishes, so the call in flight and the tool results
# after the last call are missing: a lower bound, one call behind.
# Subagent calls live in separate files and are not counted (ctx_agents.sh).
# No window/pct: the transcript does not record the context window size.
case "${1:-}" in
  "") ;;
  -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
  *) echo "context=na reason=bad_arg:$1"; exit 2 ;;
esac

sid="${CLAUDE_CODE_SESSION_ID:-}"
[ -z "$sid" ] && { echo "context=na reason=no_session"; exit 1; }
cfg="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
f=$(ls -t "$cfg"/projects/*/"$sid".jsonl 2>/dev/null | head -1)
[ -z "$f" ] && { echo "context=na reason=no_transcript"; exit 1; }

python3 - "$f" <<'PY'
import datetime, json, sys
ids, last, last_ts, model = set(), None, None, None
with open(sys.argv[1], encoding="utf-8", errors="replace") as fh:
    for line in fh:
        try:
            rec = json.loads(line)
        except ValueError:
            continue  # a line still being appended
        if rec.get("type") != "assistant" or rec.get("isSidechain"):
            continue
        msg = rec.get("message") or {}
        u, mid = msg.get("usage"), msg.get("id")
        if not u or not mid:
            continue
        ids.add(mid)
        last, last_ts, model = u, rec.get("timestamp"), msg.get("model")
if not last:
    print("context=na reason=no_usage"); sys.exit(1)
ctx = sum(last.get(k, 0) or 0 for k in (
    "input_tokens", "cache_read_input_tokens",
    "cache_creation_input_tokens", "output_tokens"))
age = "na"
if last_ts:
    t = datetime.datetime.fromisoformat(last_ts.replace("Z", "+00:00"))
    age = int((datetime.datetime.now(datetime.timezone.utc) - t).total_seconds())
print(f"context={ctx} calls={len(ids)} age_s={age} model={model or 'na'} source=transcript")
PY
