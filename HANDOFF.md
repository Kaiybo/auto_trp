# Handoff

Autonomous build loop notes. Each item: build, `tools/check.sh`, `lua5.1 tests/run.lua`, ship.

## Done
- tools/check.sh checks the version matches across the TOC, Core.lua and CHANGELOG.
- tools/check.sh fails if an /atrp command is missing from the in-game help.
- tools/check.sh also checks the TOC against the files on disk.
- README documents tools/check.sh.
- tools/check.sh: syntax check and accidental-global guard for every Lua file.

## Next ideas

- Look for small correctness gaps the tests don't cover yet.

## Not touched
- Open PRs Kaiybo/auto_trp#25 and #26 belong to other sessions; left alone.
