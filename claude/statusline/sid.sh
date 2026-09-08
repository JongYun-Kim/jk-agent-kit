#!/bin/bash
# Print the current Claude Code session id, and copy it to the local clipboard
# when the terminal will accept an OSC 52 sequence.
#
# Inside Claude Code (`! ~/.claude/statusline/sid.sh`) the TUI captures output
# and the sequence never reaches the terminal, so this only prints. Run it from
# a plain shell on the same machine to actually copy: the session id is then
# recovered from the most recently written transcript.

sid="$CLAUDE_CODE_SESSION_ID"
src="env"
if [ -z "$sid" ]; then
  # Outside Claude Code: newest transcript = session most recently active.
  newest=$(ls -t ~/.claude/projects/*/*.jsonl 2>/dev/null | head -1)
  [ -n "$newest" ] && { sid=$(basename "$newest" .jsonl); src="transcript"; }
fi
[ -z "$sid" ] && { echo "세션 ID를 찾을 수 없습니다" >&2; exit 1; }

printf '%s\n' "$sid"

copied=no
if [ -t 1 ] && { : > /dev/tty; } 2>/dev/null; then
  { printf '\033]52;c;%s\a' "$(printf %s "$sid" | base64 | tr -d '\n')" > /dev/tty; } 2>/dev/null && copied=yes
fi

if [ "$copied" = no ]; then
  echo "(클립보드 복사 안 됨 — 출력을 가로채는 환경입니다. 일반 터미널에서 실행하면 복사됩니다)" >&2
fi
[ "$src" = transcript ] && echo "(출처: 가장 최근 트랜스크립트)" >&2
exit 0
