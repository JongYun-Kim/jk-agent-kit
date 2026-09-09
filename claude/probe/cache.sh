#!/bin/bash
# Prompt-cache freshness for the current session, read from the transcript. One
# machine-parseable line — read by Claude, not by a person, so no prose and no
# thousands separators.
#
#   cache.sh            -> cache=warm ttl=1h age_s=26 left_s=3574
#   cache.sh -r         -> ... recache=62607
#   cache.sh -h         -> this help
#   failure             -> cache=na reason=no_session|no_transcript|no_usage
#
# age_s is the time since the last recorded main-thread request. The TTL renews
# on every cache hit, so left_s counts down from that request — and the turn in
# flight is not written to the transcript yet, which makes left_s a lower bound.
# recache is what the next turn re-sends once the entry is gone (last request's
# cache read + cache write), i.e. what going cold actually costs.
#
# Subagent turns are skipped: they run on their own cache entry and do not keep
# the main conversation warm. Outside Claude Code the newest transcript on the
# machine is used instead, and the line carries src=transcript.
want_recache=0
for arg in "$@"; do
  case "$arg" in
    -r|--recache) want_recache=1 ;;
    -h|--help)    sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "cache=na reason=bad_arg:$arg"; exit 2 ;;
  esac
done

src=env
sid="${CLAUDE_CODE_SESSION_ID:-}"
if [ -n "$sid" ]; then
  f=$(ls -t ~/.claude/projects/*/"$sid".jsonl 2>/dev/null | head -1)
else
  # Outside Claude Code: newest transcript = session most recently active.
  f=$(ls -t ~/.claude/projects/*/*.jsonl 2>/dev/null | head -1)
  src=transcript
fi
[ -z "$f" ] && { echo "cache=na reason=no_transcript"; exit 1; }

python3 - "$f" "$want_recache" "$src" <<'PY'
import json, sys, time, datetime

path, want_recache, src = sys.argv[1], sys.argv[2] == "1", sys.argv[3]
last, ttl = None, None
for line in open(path):
    try:
        d = json.loads(line)
    except json.JSONDecodeError:
        continue
    if d.get("type") != "assistant" or d.get("isSidechain"):
        continue
    u = (d.get("message") or {}).get("usage")
    if not u or not d.get("timestamp"):
        continue
    last = (d["timestamp"], u)
    # A turn that only reads the cache writes nothing, so the TTL is not visible
    # on every request — carry the last one that did name it.
    cc = u.get("cache_creation") or {}
    if cc.get("ephemeral_1h_input_tokens"):
        ttl = "1h"
    elif cc.get("ephemeral_5m_input_tokens"):
        ttl = "5m"
if last is None:
    print("cache=na reason=no_usage")
    raise SystemExit(1)

ts, u = last
at   = datetime.datetime.fromisoformat(ts.replace("Z", "+00:00")).timestamp()
age  = int(time.time() - at)
left = (3600 if ttl == "1h" else 300) - age
out  = [f"cache={'warm' if left > 0 else 'cold'}",
        f"ttl={ttl or 'unknown'}", f"age_s={age}", f"left_s={max(left, 0)}"]
if want_recache:
    out.append(f"recache={u.get('cache_read_input_tokens', 0) + u.get('cache_creation_input_tokens', 0)}")
if src == "transcript":
    out.append("src=transcript")
print(" ".join(out))
PY
