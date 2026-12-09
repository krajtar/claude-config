#!/usr/bin/env bash
# PreToolUse(Agent): refuse subagents that run on Fable. Replaces the CLAUDE.md prose rule.
# Limitation: a fork, or an agent with no model while the main session runs Fable,
# inherits the parent's model and has no model field here to check.
model=$(jq -r '.tool_input.model // empty')
if [[ "$model" == fable* ]]; then
  jq -n '{hookSpecificOutput:{hookEventName:"PreToolUse",permissionDecision:"deny",
    permissionDecisionReason:"Subagents never run on Fable. Use haiku for reading, sonnet for writing, opus only for a task still very hard after splitting."}}'
fi
exit 0
