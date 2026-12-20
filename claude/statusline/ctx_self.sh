#!/bin/bash
# Context length of the calling SUBAGENT: finds the transcript whose prompt
# contains TAG (a string unique to that agent's prompt; do not copy it into a
# nested agent's prompt). ctx.sh is wrong inside a subagent: it returns the
# main session's value. Value = last recorded API call (one call behind).
#
#   ctx_self.sh TAG   -> context=203376 agent=... depth=1 calls=40 age_s=3 ...
#   failure           -> context=na reason=no_session|no_tag|no_match|ambiguous
exec python3 "$(dirname "$0")/ctx_sub.py" self "$@"
