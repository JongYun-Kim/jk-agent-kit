#!/bin/bash
# Context length for the current session, read from the snapshot the status line
# writes on every render. One machine-parseable line — read by Claude, not by a
# person, so no prose and no thousands separators.
#
#   ctx.sh              -> context=243063 window=1M
#   ctx.sh -p           -> ... pct=24.3
#   ctx.sh -a           -> ... age_s=4
#   ctx.sh --all        -> both
#   failure             -> context=na reason=no_session|no_snapshot
#
# context counts the *next* request's input (last input + last output); the turn
# in flight is not included, so treat it as a lower bound. age_s is how long ago
# the status line last rendered — a large age means stale, not steady.
want_pct=0; want_age=0
for arg in "$@"; do
  case "$arg" in
    -p|--pct)  want_pct=1 ;;
    -a|--age)  want_age=1 ;;
    --all)     want_pct=1; want_age=1 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "context=na reason=bad_arg:$arg"; exit 2 ;;
  esac
done

sid="${CLAUDE_CODE_SESSION_ID:-}"
[ -z "$sid" ] && { echo "context=na reason=no_session"; exit 1; }
f=$(ls -t /tmp/claude-*/*/"$sid"/scratchpad/context.json 2>/dev/null | head -1)
[ -z "$f" ] && { echo "context=na reason=no_snapshot"; exit 1; }

python3 - "$f" "$want_pct" "$want_age" <<'PY'
import json, sys, time
d = json.load(open(sys.argv[1]))
w = int(d["context_window_size"] or 0)
if w and w % 1_000_000 == 0:  win = f"{w // 1_000_000}M"
elif w and w % 1_000 == 0:    win = f"{w // 1_000}K"
else:                         win = str(w)
out = [f"context={d['context_now']}", f"window={win}"]
if sys.argv[2] == "1": out.append(f"pct={d['context_pct']}")
if sys.argv[3] == "1": out.append(f"age_s={int(time.time() - d['updated_at'])}")
print(" ".join(out))
PY
