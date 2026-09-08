#!/usr/bin/env python3
# Claude Code statusLine — four-line layout
#   1) git    2) model    3) session    4) training
import json
import os
import subprocess
import sys
import time as _time

# ---------- ANSI helpers ----------
def ansi(code, text): return f"\033[{code}m{text}\033[0m"
def yellow(t):  return ansi("33", t)
def cyan(t):    return ansi("36", t)
def green(t):   return ansi("32", t)
def red(t):     return ansi("31", t)
def blue(t):    return ansi("34", t)
def gray(t):    return ansi("90", t)
def orange(t):  return ansi("38;5;208", t)
# NOTE: plain (uncolored) text inherits the terminal foreground — that is the
# "default colour" used for non-zero GPU figures and the project name.

try:
    data = json.load(sys.stdin)
except Exception:
    data = {}

# ---------- configuration ----------
# Which directory the git items are read from:
#   "auto"    — the session's cwd when that is inside a git repo, otherwise the
#               project root. Needs no per-machine tuning.  [default]
#   "current" — always follow the cwd, even outside a repo
#   "project" — always pin to the project root
GIT_BASE = "auto"

cwd         = data.get("cwd") or ""
workspace   = data.get("workspace") or {}
project_dir = workspace.get("project_dir") or cwd
current_dir = workspace.get("current_dir") or cwd
model_info  = data.get("model") or {}
ctx         = data.get("context_window") or {}
cost        = data.get("cost") or {}
agent_info  = data.get("agent") or {}
session_id  = data.get("session_id") or ""


# ---------- generic helpers ----------
def sh(cmd, timeout=1.5, ignore_rc=False):
    """Run a command, return stripped stdout ('' on failure)."""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return r.stdout.strip() if (ignore_rc or r.returncode == 0) else ""
    except Exception:
        return ""

def fmt_remaining(ts):
    """Seconds-until-`ts` as a compact d/h/m string."""
    if not ts:
        return "?"
    diff = int(ts) - int(_time.time())
    if diff <= 0:
        return "now"
    d, h, m = diff // 86400, (diff % 86400) // 3600, (diff % 3600) // 60
    return f"{d}d{h}h" if d else (f"{h}h{m}m" if h else f"{m}m")

# The status line only re-renders on activity, so a self-updating "N minutes
# ago" is impossible — it would freeze along with everything else. Stamping the
# render clock instead lets the reader diff it against the real time.
now_struct = _time.localtime()
clock_hm   = _time.strftime("%H:%M", now_struct)
tz_name    = _time.strftime("%Z", now_struct) or ""
gpu_icon   = "🐋" if "2" in clock_hm else "🖥️"

def fmt_money(v):
    """At most three significant digits: $1.02 / $62.9 / $101."""
    if v is None:
        return "$-.--"
    v = float(v)
    if v >= 100: return f"${v:.0f}"
    if v >= 10:  return f"${v:.1f}"
    return f"${v:.2f}"

def fmt_short(sec):
    """Compact age: 45s / 45m / 8h / 3d / 2y."""
    sec = int(sec)
    if sec < 60:       return f"{sec}s"
    if sec < 3600:     return f"{sec // 60}m"
    if sec < 86400:    return f"{sec // 3600}h"
    if sec < 31536000: return f"{sec // 86400}d"
    return f"{sec // 31536000}y"

def fmt_age(sec):
    sec = int(sec)
    if sec < 60:    return f"{sec}s"
    if sec < 3600:  return f"{sec // 60}m"
    if sec < 86400: return f"{sec // 3600}h{(sec % 3600) // 60}m"
    return f"{sec // 86400}d"

def resolve_git_cwd():
    """Pick the directory the git fields describe (see GIT_BASE)."""
    cur, proj = current_dir or cwd, project_dir or cwd
    if GIT_BASE == "project":
        return proj
    if GIT_BASE == "current" or cur == proj:
        return cur
    # auto: only pay for the extra check when the session has wandered off
    inside = sh(["git", "-C", cur, "--no-optional-locks", "rev-parse", "--show-toplevel"])
    return cur if inside else proj

git_cwd = resolve_git_cwd()

# ================= LINE 1 : git =================
# GitHub -> repo name straight from the payload (no subprocess), icon 📁
# anything else (e.g. Overleaf) -> parse `git remote`, icon 🍃
project_name, project_icon = "", "📁"
repo_meta = workspace.get("repo") or {}
if "github" in (repo_meta.get("host") or "").lower() and repo_meta.get("name"):
    project_name = repo_meta["name"]
if not project_name and git_cwd:
    url = sh(["git", "-C", git_cwd, "--no-optional-locks", "remote", "get-url", "origin"])
    if url:
        seg = url.rstrip("/")
        if seg.endswith(".git"):
            seg = seg[:-4]
        project_name = seg.split("/")[-1].split(":")[-1]
        if project_name:
            project_icon = "🍃"   # a remote exists, but it is not GitHub
if not project_name:
    project_name = os.path.basename(project_dir.rstrip("/")) if project_dir else ""

branch = ""
if git_cwd:
    branch = sh(["git", "-C", git_cwd, "--no-optional-locks", "symbolic-ref", "--short", "HEAD"]) \
        or sh(["git", "-C", git_cwd, "--no-optional-locks", "rev-parse", "--short", "HEAD"])

tree_bits = []
if git_cwd:
    dirty = sh(["git", "-C", git_cwd, "--no-optional-locks", "status", "--porcelain"])
    rows = [x for x in dirty.splitlines() if x.strip()]
    n_untracked = len([x for x in rows if x.startswith("??")])
    n_tracked   = len(rows) - n_untracked
    if not rows:
        tree_bits.append(green("clean"))
    else:
        if n_tracked:
            tree_bits.append(yellow(f"±{n_tracked}"))
        if n_untracked:
            # Untracked files are invisible to ✏️ (git has nothing to diff them against)
            tree_bits.append(gray(f"+{n_untracked}?"))
    ab = sh(["git", "-C", git_cwd, "--no-optional-locks", "rev-list",
             "--left-right", "--count", "@{u}...HEAD"])
    if ab:
        try:
            behind, ahead = (int(x) for x in ab.split())
            if ahead or behind:
                tree_bits.append(cyan(f"↑{ahead}") + gray(f"↓{behind}"))
        except Exception:
            pass

last_commit = ""
if git_cwd:
    raw = sh(["git", "-C", git_cwd, "--no-optional-locks", "log", "-1", "--format=%h %ct"])
    if raw:
        try:
            sha, ts = raw.split()
            last_commit = f"{sha} {fmt_short(_time.time() - float(ts))}"
        except Exception:
            last_commit = raw

# Working-tree diff against HEAD, read from GIT_BASE. Untracked files are not
# counted — git itself has nothing to diff them against.
diff_added, diff_removed = 0, 0
if git_cwd:
    numstat = sh(["git", "-C", git_cwd, "--no-optional-locks", "diff", "--numstat", "HEAD"]) \
        or sh(["git", "-C", git_cwd, "--no-optional-locks", "diff", "--numstat"])
    for row in numstat.splitlines():
        cols = row.split("\t")
        if len(cols) >= 2:
            try:
                diff_added   += int(cols[0])
                diff_removed += int(cols[1])
            except ValueError:
                pass          # binary files report "-"

# Lines Claude changed during this session (payload, not git).
sess_added   = cost.get("total_lines_added")   or 0
sess_removed = cost.get("total_lines_removed") or 0

line1_parts = []
if project_name:
    line1_parts.append(f"{project_icon} {project_name}")
if branch:
    line1_parts.append(f"🌿 {cyan(branch)}")
if tree_bits:
    line1_parts.append("🌳 " + " ".join(tree_bits))
if diff_added or diff_removed:
    line1_parts.append("✏️ " + green(f"+{diff_added}") + "/" + red(f"-{diff_removed}"))
if last_commit:
    line1_parts.append(gray(f"🕐 {last_commit}"))
if current_dir:
    line1_parts.append(f"👁️ {blue(current_dir)}")
line1 = "  ".join(line1_parts)

# ================= LINE 2 : model =================
model_display = model_info.get("display_name") or model_info.get("id") or "Unknown"
model_display = model_display.replace(" context)", ")").replace("[", "").replace("]", "")

EFFORT_STYLE = {"low": ("low", yellow), "medium": ("med", yellow), "high": ("high", yellow),
                "xhigh": ("xhigh", cyan), "max": ("max", green)}
effort_level = (data.get("effort") or {}).get("level")
effort_str = None
if effort_level:
    label, colorfn = EFFORT_STYLE.get(effort_level, (str(effort_level), red))
    effort_str = f"⚡{colorfn(label)}"

used_pct = ctx.get("used_percentage")
if used_pct is not None:
    pct_val = float(used_pct)
    # Always light at least one cell for a non-zero context, or a low
    # percentage renders as an all-empty bar that reads like 'no data'.
    filled  = max(1, round(pct_val / 100 * 15)) if pct_val > 0 else 0
    win     = ctx.get("context_window_size")
    sfx     = ""
    if win and int(win) != 1_000_000:
        w = int(win)
        sfx = " (" + (f"{w / 1e6:g}M" if w >= 1e6 else f"{w / 1000:g}K") + ")"
    # Actual context length reads better than a percentage; total_input_tokens
    # is the current context size (used_percentage is an integer, so deriving
    # tokens from it would round to the nearest 1% of the window).
    used_tok = ctx.get("total_input_tokens")
    if not used_tok and win:
        used_tok = int(win) * pct_val / 100
    label = "█" * filled + "░" * (15 - filled) + f" {(used_tok or 0) / 1000:.0f}K{sfx}"
    context_str = red(label) if pct_val >= 49 else (yellow(label) if pct_val >= 30 else green(label))
else:
    context_str = gray("context ?")

tin  = ctx.get("total_input_tokens")  or 0
tout = ctx.get("total_output_tokens") or 0

def fmt_k(n):
    """2.3K / 70.5K / 139K — one decimal below 100K, integer at or above."""
    k = n / 1000
    return f"{k:.0f}K" if k >= 100 else f"{k:.1f}K"

# Prompt cache, phrased as consequences rather than raw counters.
pc = data.get("prompt_cache") or {}
cache_str = None
if pc:
    warm     = pc.get("warm")
    hit      = pc.get("hit_ratio")
    misses   = pc.get("misses") or 0
    left     = fmt_remaining(pc.get("expires_at"))
    rebuild  = pc.get("recache_tokens_if_cold") or 0
    reuse    = f"{float(hit) * 100:.0f}%" if hit is not None else "?"
    if warm and left != "now":
        col  = green if (hit or 0) >= 0.9 else yellow
        bits = [col("warm"), gray(reuse), gray(left)]
        if misses:
            bits.append(yellow(f"{misses} miss"))
    else:
        bits = [red("cold"), gray(f"next call re-sends {rebuild / 1000:.0f}K")]
    cache_str = "🗃️ " + gray("·").join(bits)

line2_parts = [f"🧠 {model_display}"]
if effort_str:
    line2_parts.append(effort_str)
line2_parts.append(context_str)
# Only the output half: the context figure above already *is* total_input_tokens,
# while this turn's output is not folded into it until the next request.
line2_parts.append(gray(f"🪙 out {fmt_k(tout)}"))
if sess_added or sess_removed:
    line2_parts.append("🪄 " + green(f"+{sess_added}") + "/" + red(f"-{sess_removed}"))
if cache_str:
    line2_parts.append(cache_str)
line2 = "  ".join(line2_parts)

# ================= LINE 3 : session =================
session_name = data.get("session_name") or ""

duration_ms = cost.get("total_duration_ms")
if duration_ms is not None:
    total_s = int(float(duration_ms) / 1000)
    dur_str = f"{total_s // 60}m{total_s % 60}s"
else:
    dur_str = "0m 0s"

total_cost = cost.get("total_cost_usd")

def rate_color(pct): return red if pct >= 75 else (yellow if pct >= 50 else green)

def fmt_rate(label, info):
    if not info:
        return None
    pct = info.get("used_percentage", 0)
    return (gray(f"{label}:") + rate_color(pct)(f"{pct:.0f}%")
            + gray("|") + "↻" + fmt_remaining(info.get("resets_at")))

rate_limits = data.get("rate_limits") or {}
rl_parts = [x for x in (fmt_rate("5h", rate_limits.get("five_hour")),
                        fmt_rate("7d", rate_limits.get("seven_day"))) if x]

# Latest-version lookup. The stamp file is shared by every session on this
# machine and is touched *before* spawning, so N concurrent sessions still
# trigger at most one fetch per TTL. A failed fetch simply waits out the TTL.
VER_CACHE = os.path.expanduser("~/.claude/.latest-version")
VER_STAMP = VER_CACHE + ".stamp"
VER_TTL   = 21600  # 6h

def latest_version():
    cached = ""
    try:
        cached = open(VER_CACHE).read().strip()
    except Exception:
        pass
    try:
        last_try = os.stat(VER_STAMP).st_mtime
    except Exception:
        last_try = 0
    if _time.time() - last_try > VER_TTL:
        try:
            open(VER_STAMP, "w").close()
            subprocess.Popen(
                ["bash", "-c",
                 "curl -sf --max-time 10 https://registry.npmjs.org/@anthropic-ai/claude-code/latest"
                 " | python3 -c 'import json,sys; print(json.load(sys.stdin)[\"version\"])'"
                 f" > {VER_CACHE}.tmp 2>/dev/null && mv {VER_CACHE}.tmp {VER_CACHE}"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except Exception:
            pass
    return cached

ver = data.get("version")
ver_str = None
if ver:
    newest = latest_version()
    if newest and newest == ver:
        ver_str = gray("🏷️ " + ver.split(".")[-1] + " ") + green("latest")
    elif newest:
        ver_str = yellow(f"🏷️ v{ver}") + gray(" (") + red(newest) + gray(")")
    else:
        ver_str = gray(f"🏷️ v{ver}")

line3_parts = []
if rl_parts:
    line3_parts.append("🔋 " + " ".join(rl_parts))
line3_parts.append(gray(f"⏱️ {dur_str}"))
line3_parts.append(gray(f"💵 {fmt_money(total_cost)}"))
if session_id:
    line3_parts.append(gray(f"🆔 {session_id}"))
if session_name:
    line3_parts.append(gray(f"🔖 {session_name}"))
if agent_info.get("name"):
    line3_parts.append(cyan(f"[agent: {agent_info['name']}]"))
line3 = "  ".join(line3_parts)

# ================= LINE 4 : training =================
# GPU. Any failure (no nvidia-smi, no driver, timeout, unparsable output)
# degrades to a gray "n/a" — the line is never dropped and never blocks.
gpu_raw = sh(["nvidia-smi", "--query-gpu=utilization.gpu,memory.used,memory.total",
              "--format=csv,noheader,nounits"], timeout=1.5)
gpu_cards, gpu_total = [], None
for row in gpu_raw.splitlines():
    try:
        u, used, tot = (x.strip() for x in row.split(","))
        gpu_cards.append((int(u), int(used) / 1024))
        gpu_total = int(tot) / 1024
    except Exception:
        pass

if gpu_cards:
    cells = []
    for i, (u, vram) in enumerate(gpu_cards):
        u_s = f"{u}%"
        v_s = f"{vram:.0f}G"
        cells.append(gray(f"{i}:") + (gray(u_s) if u == 0 else u_s)
                     + gray("·") + (gray(v_s) if vram < 0.5 else v_s))
    gpu_str = f"{gpu_icon} " + "  ".join(cells) + (gray(f" ({gpu_total:.0f}G)") if gpu_total else "")
else:
    gpu_str = gray(f"{gpu_icon} n/a")

# Newest training artifact by mtime — no process access, so container PID
# namespaces don't matter. Rooted at project_dir (not cwd) so `cd` is irrelevant.
ART_NAMES = ["*.ckpt", "*.pt", "*.pth", "*.safetensors", "*.h5",
             "checkpoint*", "events.out.tfevents*", "*.pkl", "result.json"]
def artifact_roots():
    """Where to look for training artifacts. Framework env vars are honoured
    first, so a non-default output directory needs no edit here; roots that do
    not exist are skipped by find_newest(), so extra entries are free.
    Override wholesale with CLAUDE_STATUSLINE_ART_ROOTS=/path/a:/path/b."""
    cand = [(project_dir, "ckpt")]
    for var, label in (("TUNE_RESULT_DIR", "ray"), ("RAY_RESULTS_DIR", "ray"),
                       ("WANDB_DIR", "wandb"), ("MLFLOW_TRACKING_URI", "mlflow")):
        v = os.environ.get(var, "")
        if v and not v.startswith(("http://", "https://")):
            cand.append((os.path.expanduser(v), label))
    cand.append((os.path.expanduser("~/ray_results"), "ray"))
    if project_dir:
        cand.append((os.path.join(project_dir, "wandb"), "wandb"))
    for extra in os.environ.get("CLAUDE_STATUSLINE_ART_ROOTS", "").split(":"):
        if extra:
            cand.append((os.path.expanduser(extra), "art"))
    seen, out = set(), []
    for path, label in cand:
        if path and path not in seen:
            seen.add(path)
            out.append((path, label))
    return out

ART_ROOTS = artifact_roots()
ART_TTL = 20  # seconds — find() is far slower than everything else here

def find_newest(root, maxdepth=6):
    if not root or not os.path.isdir(root):
        return None
    expr = []
    for i, n in enumerate(ART_NAMES):
        if i:
            expr.append("-o")
        expr += ["-name", n]
    out = sh(["find", root, "-maxdepth", str(maxdepth), "-type", "f", "-mmin", "-1440", "("]
             + expr + [")", "-printf", "%T@ %p\n"], timeout=2.5, ignore_rc=True)
    best = None
    for ln in out.splitlines():
        try:
            ts, path = ln.split(" ", 1)
            ts = float(ts)
            if best is None or ts > best[0]:
                best = (ts, path)
        except Exception:
            pass
    return best

art_cache = os.path.join(data.get("scratchpad_dir") or "/tmp", ".artifact-cache.json")
art = None
try:
    if _time.time() - os.stat(art_cache).st_mtime < ART_TTL:
        art = json.load(open(art_cache))
except Exception:
    art = None
if art is None:
    best, best_label = None, ""
    for root, label in ART_ROOTS:
        hit = find_newest(root)
        if hit and (best is None or hit[0] > best[0]):
            best, best_label = hit, label
    art = {"ts": best[0], "path": best[1], "label": best_label} if best else {}
    try:
        with open(art_cache, "w") as fh:
            json.dump(art, fh)
    except Exception:
        pass

if art:
    age = _time.time() - art["ts"]
    body = f"{art['label']} {fmt_age(age)}"
    trial = os.path.basename(os.path.dirname(art["path"])) or "?"
    if len(trial) > 22:
        trial = trial[:21] + "…"
    # Fresh (<1h) reads in the default foreground; anything older fades to gray.
    art_str = "🏃 " + (body if age < 3600 else gray(body)) + gray(f" {trial}")
else:
    art_str = gray("🏃 idle")

line4_parts = [gpu_str, art_str]
if ver_str:
    line4_parts.append(ver_str)
line4_parts.append(gray(f"ℹ️ {clock_hm} {tz_name}".rstrip()))
line4 = "  ".join(line4_parts)

print(line1)
print(line2)
print(line3)
print(line4)

# ---------- side-channel files ----------
try:
    open("/tmp/ctx", "w").write(str(tin + tout))   # legacy, machine-wide
except Exception:
    pass

# Per-session snapshot: /tmp/ctx is shared by all concurrent sessions, so its
# value belongs to whichever rendered last. scratchpad_dir is session-unique.
try:
    sdir = data.get("scratchpad_dir")
    if sdir and os.path.isdir(sdir):
        # total_input_tokens is the context of the *last* request; that request's
        # output is not folded in until the next one. context_now/context_pct are
        # the projected size of the next request, which is what a threshold
        # ("compact at 70%") should actually be compared against.
        _win = ctx.get("context_window_size") or 0
        _now = tin + tout
        snap = {"session_id": session_id,
                "context_now": _now,
                "context_pct": round(_now / _win * 100, 1) if _win else None,
                "context_window_size": _win or None,
                "used_percentage": ctx.get("used_percentage"),
                "remaining_percentage": ctx.get("remaining_percentage"),
                "total_input_tokens": tin,
                "total_output_tokens": tout,
                "updated_at": int(_time.time())}
        tmp = os.path.join(sdir, ".context.json.tmp")
        with open(tmp, "w") as fh:
            json.dump(snap, fh)
        os.replace(tmp, os.path.join(sdir, "context.json"))
except Exception:
    pass
