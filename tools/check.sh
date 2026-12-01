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
# TOC: every listed file exists, every Lua file is listed (Bindings.xml loads by itself)
toc=$(grep -v '^#' AutoTRP/AutoTRP.toc | tr -d '\r' | sed 's|\\|/|g' | grep -v '^[[:space:]]*$')
for t in $toc; do [ -f "AutoTRP/$t" ] || { echo "toc lists missing file: $t"; bad=1; }; done
for f in $(cd AutoTRP && find . -name '*.lua' | sed 's|^\./||'); do
  grep -qxF "$f" <<<"$toc" || { echo "not in toc: $f"; bad=1; }
done
# Every /atrp command is in the in-game help and the README (settings-window aliases excepted; off is listed with on)
for c in $(grep -o 'cmd == "[a-z]*"' AutoTRP/UI.lua | sed 's/.*"\(.*\)"/\1/' | sort -u); do
  case $c in settings|config) continue;; esac
  grep -q "/atrp $c" AutoTRP/UI.lua || { echo "/atrp $c is not in the help"; bad=1; }
  case $c in off) ;; *) grep -q "/atrp $c" README.md || { echo "/atrp $c is not in the README"; bad=1; };; esac
done
# One version everywhere: TOC Version and Title, ns.VERSION, the newest CHANGELOG entry
v=$(sed -n 's/^## Version:[[:space:]]*\([^[:space:]]*\).*/\1/p' AutoTRP/AutoTRP.toc | tr -d '\r')
grep -q "^## Title:.*$v" AutoTRP/AutoTRP.toc || { echo "toc Title is not $v"; bad=1; }
grep -q "^ns.VERSION = \"$v\"" AutoTRP/Core.lua || { echo "ns.VERSION is not $v"; bad=1; }
[ "$(grep -m1 '^## ' CHANGELOG.md | awk '{print $2}')" = "$v" ] || { echo "newest CHANGELOG entry is not $v"; bad=1; }
# Only what WoW's Lua has: no io, require, dofile/loadfile, package, debug, or os beyond time/date/clock
# (they'd work in the offline tests and fail in game).
if grep -rnE '\bio\.|\brequire[[:space:]]*\(|\bdofile\b|\bloadfile\b|\bpackage\.|\bdebug\.|\bos\.(execute|exit|getenv|remove|rename|tmpname)' AutoTRP --include=*.lua; then
  echo "uses a standard library function WoW doesn't have (above)"; bad=1
fi
# Nor library functions from Lua 5.2 and later (luac5.1 catches the syntax, not these).
if grep -rnE '\btable\.(unpack|pack|move)\b|\butf8\.|\bmath\.(tointeger|type|ult)\b|\bstring\.(pack|unpack|packsize)\b|\bcoroutine\.(isyieldable|close)\b' AutoTRP --include=*.lua; then
  echo "uses a Lua 5.2+ library function WoW's Lua 5.1 doesn't have (above)"; bad=1
fi
# Nor string escapes and pattern classes 5.1 reads differently, with no error: \x41, \z, \u{...}, %g.
if grep -rnE '\\x[0-9a-fA-F]{2}|\\z|\\u\{|%g' AutoTRP --include=*.lua; then
  echo "uses a string escape or pattern class Lua 5.1 doesn't understand (above)"; bad=1
fi
# No bare print(): everything the addon says goes through ns.Print, so a stray one is a debug leftover.
if grep -rnE '(^|[^.:%[:alnum:]_])print\(' AutoTRP --include=*.lua; then
  echo "a bare print() (above): use ns.Print, or remove the debug line"; bad=1
fi
[ $bad = 0 ] && echo "check: ok" || { echo "check: FAILED"; exit 1; }
