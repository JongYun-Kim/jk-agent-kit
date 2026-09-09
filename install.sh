#!/usr/bin/env bash
# Install components of this kit into ~/.claude on the current machine.
#
#   ./install.sh                       list components
#   ./install.sh statusline            copy statusline/ into ~/.claude, wire settings.json
#   ./install.sh probe                 copy probe/ into ~/.claude (session probes, no settings)
#   ./install.sh attribution           strip Claude attribution from commits and PRs
#   ./install.sh statusline --link     symlink instead of copy (tracks git pull)
#   ./install.sh statusline --short    use the 2-line status line
#   ./install.sh --all                 every component
#
# Copy is the default: the target keeps working if this repo is deleted, which
# is what containers want. --link is for a machine where you want `git pull` to
# take effect without reinstalling.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="${CLAUDE_HOME:-$HOME/.claude}"
COMPONENTS=(statusline probe attribution)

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
    -h|--help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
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
  mkdir -p "$(dirname "$dst")"   # ~/.claude may not exist yet on a new machine
  if [ "$MODE" = link ]; then
    [ -e "$dst" ] && [ ! -L "$dst" ] && { mv "$dst" "$dst.bak"; echo "  moved existing $dst -> $dst.bak"; }
    rm -f "$dst"
    ln -s "$src" "$dst"
    echo "  linked $dst -> $src"
  else
    # A leftover symlink from --link would make cp resolve through it and copy
    # each file onto itself; drop it first so copy mode can take over.
    if [ -L "$dst" ]; then rm -f "$dst"; echo "  replaced symlink $dst with a real directory"; fi
    mkdir -p "$dst"
    cp -f "$src"/* "$dst"/
    echo "  copied $src/* -> $dst/"
  fi
}

# Merge one top-level key from a fragment into ~/.claude/settings.json, leaving
# every other key alone. A whole-file copy would silently drop the machine's
# own permissions/env/model settings.
merge_settings() {  # merge_settings <fragment.json> [statusline script basename]
  local frag="$1" fixup="${2:-}"
  python3 - "$DEST/settings.json" "$frag" "$fixup" <<'PY'
import json, os, sys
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
os.makedirs(os.path.dirname(target), exist_ok=True)
cur.update(new)
with open(target, "w") as f:
    json.dump(cur, f, indent=2)
    f.write("\n")
print(f"  set {', '.join(new)} in {target}")
PY
}

# One backup per run, not per component: with --all, a per-component backup
# would leave .bak holding a half-installed file instead of the original.
if [ -f "$DEST/settings.json" ]; then
  cp -p "$DEST/settings.json" "$DEST/settings.json.bak"
  echo "backed up $DEST/settings.json -> settings.json.bak"
fi

for c in "${WANTED[@]}"; do
  case "$c" in
    statusline)
      echo "statusline:"
      place "$REPO/claude/statusline" "$DEST/statusline"
      if [ "$MODE" = copy ]; then chmod +x "$DEST"/statusline/*.sh; fi
      merge_settings "$REPO/settings/statusline.json" \
        "$([ "$VARIANT" = short ] && echo statusline-short || echo '')"
      # sid.sh used to live here and moved to the probe component. Copy mode
      # never deletes, so an install predating the move would keep serving a
      # stale copy from the old path.
      if [ "$MODE" = copy ] && [ ! -L "$DEST/statusline" ] && [ -f "$DEST/statusline/sid.sh" ]; then
        rm -f "$DEST/statusline/sid.sh"
        echo "  removed stale sid.sh (now in the probe component)"
      fi
      echo "  restart Claude Code to pick it up"
      ;;
    probe)
      # Files-only: run on demand, nothing to wire into settings.json.
      echo "probe:"
      place "$REPO/claude/probe" "$DEST/probe"
      if [ "$MODE" = copy ]; then chmod +x "$DEST"/probe/*.sh; fi
      echo "  session probes ready: ~/.claude/probe/cache.sh, sid.sh"
      ;;
    attribution)
      # Settings-only: no files to place.
      echo "attribution:"
      merge_settings "$REPO/settings/attribution.json"
      echo "  commits and PRs will carry no Claude attribution"
      ;;
    *)
      echo "unknown component: $c (have: ${COMPONENTS[*]})" >&2; exit 2 ;;
  esac
done
