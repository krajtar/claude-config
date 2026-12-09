# Changelog

All notable changes to this project are documented here.

## [Unreleased] - 2026-08-30

### Added
- `guard-git-main.sh` hook: asks before a push to main, a merge into main, a force-push or `gh pr merge`, and blocks commits carrying a `Claude-Session:` trailer
- `guard-agent-model.sh` hook: blocks subagents on Fable
- Permission rules: deny edits to `~/.claude/CLAUDE-managed.md`; ask before `kubectl delete`/`patch`/`replace`
- `--remote-control` flag applied to all real `claude` invocations from the shell wrapper (menu choices, `ch`, `cs`)
- `CLAUDE-base.md` rule: always commit at the end of any work that produced artifacts (code, config, docs), without pushing/merging past what's already confirmed

### Changed
- Agent-facing text audited: `CLAUDE-base.md` cut from 6.4 KB to 3.8 KB by dropping rules Claude Code already follows, duplicates, and rules now enforced by settings or hooks; added rules banning `Claude-Session:` trailers and letting short imperatives skip a skill's confirmation step
- Skills trimmed of repeated rules and caps; `review` now uses the `reviewer` agent's severities; `explore` fans out only for questions spanning several areas and no longer pins Haiku; `oneshot` drops its redundant Opus pin; subagent "200k context" figure removed
- Cache freshness alert moved from the shell `Stop` hook to the `cache-timer` plugin (this repo is now its local marketplace): one timer per session instead of one shared `/tmp` timer, subagent turns ignored, in-app toast added, and no detached `sleep` process
- Statusline reads the cache expiry per session from `~/.claude/cache-timer/<session_id>.ts`
- Renamed the interactive shell wrapper from `claude()` to `c()` so it never shadows the real `claude` binary — plain `claude` invocations (scripts, muscle memory, other tools) now always run the actual command untouched
- `ch`/`cs` are now plain aliases straight to the real `claude` binary instead of routing through the wrapper function
- Statusline cache freshness timer changed from 5 minutes to 1 hour, with the alert firing 5 min before expiry (~55 min after a response) instead of 1 min before

### Fixed
- `k8s-force-cleanup`: the finalizer-removal step only printed names; it now patches them out

### Removed
- `CLAUDE-macos.md` and `CLAUDE-linux.md` (clipboard/open/package-manager hints the model already knows)
- `cache-timer-reset.sh` / `cache-timer-play-sound.sh` and the `Stop` hook; the installer deletes the installed copies and stops a pending legacy timer
- SafeClaw container integration entirely: `sc`, `scg`, `dashboard` functions, the `SAFECLAW_DIR` variable, and the container-related menu options in `c`
