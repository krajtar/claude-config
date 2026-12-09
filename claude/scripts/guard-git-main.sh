#!/usr/bin/env bash
# PreToolUse(Bash): ask before pushing to main/master, merging into it, or force-pushing;
# deny commits whose inline message carries a Claude-Session: trailer.
# Backstop for the CLAUDE.md git rules, which stay. Matching is best-effort: it covers
# the usual spellings, not every way a shell command can be written.
cmd=$(jq -r '.tool_input.command // empty')
cwd=$(jq -r '.cwd // empty')
branch=$(git -C "${cwd:-.}" symbolic-ref --short -q HEAD 2>/dev/null)
on_main=false; [[ "$branch" == main || "$branch" == master ]] && on_main=true
reason=""
# Session-link trailers stay out of commits (global CLAUDE.md git rule).
if [[ "$cmd" =~ git[[:space:]].*commit && "$cmd" == *Claude-Session:* ]]; then
  jq -n '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",
    permissionDecisionReason:"Drop the Claude-Session: trailer; commit messages carry no attribution or session links."}}'
  exit 0
fi
if [[ "$cmd" =~ git[[:space:]].*push ]]; then
  if [[ "$cmd" =~ (--force|[[:space:]]-f([[:space:]]|$)|--force-with-lease|[[:space:]]\+) ]]; then
    reason="force-push"
  elif [[ "$cmd" =~ push.*[[:space:]:](main|master)([[:space:]]|$) ]] || $on_main; then
    reason="push to main"
  fi
elif [[ "$cmd" =~ gh[[:space:]]+pr[[:space:]]+merge ]]; then
  reason="merging a PR"
elif [[ "$cmd" =~ git[[:space:]].*merge([[:space:]]|$) ]] && $on_main; then
  reason="merge into main"
fi
if [[ -n "$reason" ]]; then
  jq -n --arg r "$reason" '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"ask",
    permissionDecisionReason:("Confirm " + $r + " (global CLAUDE.md git rule).")}}'
fi
exit 0
