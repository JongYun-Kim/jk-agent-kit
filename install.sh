#!/usr/bin/env bash
# Install components of this kit into ~/.claude on the current machine.
#
#   ./install.sh                     list components
#   ./install.sh statusline          copy statusline/ into ~/.claude, wire settings.json
#   ./install.sh statusline --link   symlink instead of copy (tracks git pull)
#   ./install.sh statusline --short  use the 2-line status line
#   ./install.sh --all               every component
#
# Copy is the default: the target keeps working if this repo is deleted, which
# is what containers want. --link is for a machine where you want `git pull` to
# take effect without reinstalling.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="${CLAUDE_HOME:-$HOME/.claude}"
COMPONENTS=(statusline)

MODE=copy
VARIANT=long
WANTED=()

for arg in "$@"; do
  case "$arg" in
    --link)  MODE=link ;;
    --copy)  MODE=copy ;;
    --short) VARIANT=short ;;
    --long)  VARIANT=long ;;
    --all)   WANTED=("${COMPONENTS[@]}") ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    -*) echo "unknown option: $arg" >&2; exit 2 ;;
    *)  WANTED+=("$arg") ;;
  esac
done

if [ ${#WANTED[@]} -eq 0 ]; then
  echo "usage: ./install.sh <component>... [--link] [--short]"
  echo "components: ${COMPONENTS[*]}"
  exit 0
fi

command -v python3 >/dev/null || { echo "python3 is required" >&2; exit 1; }

place() {  # place <src-dir> <dest-dir>
  local src="$1" dst="$2"
  if [ "$MODE" = link ]; then
    [ -e "$dst" ] && [ ! -L "$dst" ] && { mv "$dst" "$dst.bak"; echo "  moved existing $dst -> $dst.bak"; }
    rm -f "$dst"
    ln -s "$src" "$dst"
    echo "  linked $dst -> $src"
  else
    mkdir -p "$dst"
    cp -f "$src"/* "$dst"/
    echo "  copied $src/* -> $dst/"
  fi
}

# Merge one top-level key from a fragment into ~/.claude/settings.json, leaving
# every other key alone. A whole-file copy would silently drop the machine's
# own permissions/env/model settings.
merge_settings() {  # merge_settings <fragment.json> [sed-expr for command]
  local frag="$1" fixup="${2:-}"
  python3 - "$DEST/settings.json" "$frag" "$fixup" <<'PY'
import json, os, shutil, sys
target, frag, fixup = sys.argv[1], sys.argv[2], sys.argv[3]
new = json.load(open(frag))
if fixup:
    new["statusLine"]["command"] = new["statusLine"]["command"].replace("statusline-long", fixup)
cur = {}
if os.path.exists(target):
    try:
        cur = json.load(open(target))
    except json.JSONDecodeError:
        sys.exit(f"  {target} is not valid JSON — fix it, then rerun")
    shutil.copy2(target, target + ".bak")
    print(f"  backed up {target} -> {target}.bak")
os.makedirs(os.path.dirname(target), exist_ok=True)
cur.update(new)
with open(target, "w") as f:
    json.dump(cur, f, indent=2)
    f.write("\n")
print(f"  set {', '.join(new)} in {target}")
PY
}

for c in "${WANTED[@]}"; do
  case "$c" in
    statusline)
      echo "statusline:"
      place "$REPO/claude/statusline" "$DEST/statusline"
      if [ "$MODE" = copy ]; then chmod +x "$DEST"/statusline/*.sh; fi
      merge_settings "$REPO/settings/statusline.json" \
        "$([ "$VARIANT" = short ] && echo statusline-short || echo '')"
      echo "  restart Claude Code to pick it up"
      ;;
    *)
      echo "unknown component: $c (have: ${COMPONENTS[*]})" >&2; exit 2 ;;
  esac
done
