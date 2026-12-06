#!/bin/bash
# Stream CmdEJ logs in real time (Ctrl+C to quit)
#   ./log.sh       verbose: also Command down/up and cancel reasons
#   ./log.sh -q    only switches, startup and errors
set -euo pipefail

LEVEL="debug"
if [[ "${1:-}" == "-q" ]]; then
    LEVEL="info"
fi

exec log stream --predicate 'subsystem == "local.cmdej"' --level "$LEVEL" --style compact
