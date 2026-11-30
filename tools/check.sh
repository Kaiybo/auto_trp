#!/usr/bin/env bash
# Static check: every Lua file parses, and no file writes a global outside the allowlist.
# Run from the repo root: tools/check.sh
set -u
ALLOW='^(AutoTRPDB|AutoTRPCharDB|AutoTRP_[A-Za-z]+|BINDING_HEADER_AUTOTRP|BINDING_NAME_AUTOTRP_[A-Z_]+|SLASH_AUTOTRP[0-9]+)$'
bad=0
for f in $(find AutoTRP -name '*.lua' | sort); do
  luac5.1 -p "$f" || { bad=1; continue; }
  for g in $(luac5.1 -l -p "$f" | awk '/SETGLOBAL/{print $NF}' | sort -u); do
    [[ "$g" =~ $ALLOW ]] || { echo "global write: $f $g"; bad=1; }
  done
done
[ $bad = 0 ] && echo "check: ok" || { echo "check: FAILED"; exit 1; }
