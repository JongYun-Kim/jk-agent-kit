#!/bin/bash
# Context length of every subagent of the current session (run by the MAIN
# session). One machine-parseable line per agent, nested agents listed
# separately (depth, parent), never summed. Value = last recorded API call,
# which lags a running agent by one call. See ctx_sub.py.
#
#   ctx_agents.sh            -> all subagents of this session
#   ctx_agents.sh --running  -> only agents not marked finished
exec python3 "$(dirname "$0")/ctx_sub.py" agents "$@"
