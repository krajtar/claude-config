---
name: review
description: Code review — dispatches review agents on current diff, categorizes issues as Critical/Important/Minor. Read-only unless user asks for fixes. Use when the user asks to look over, check, critique, or give feedback on a diff/PR/MR/branch/changes, asks "any issues with this?", or asks "what do you think?" about code they've written or staged — not just explicit "review" requests.
allowed-tools: Read, Grep, Glob, Bash, Agent
argument-hint: [scope:local|pushed|commit] [feature:description] [commit:hash]
---

Review code changes and report issues. Read-only unless the user asks for fixes.

## Process

1. **Detect scope** (from `$ARGUMENTS` or auto-detect):
   - `scope:local` → `git diff` (unstaged) + `git diff --staged`
   - `scope:pushed` → `git diff main...HEAD`
   - `scope:commit` → `git diff HEAD~1..HEAD` (or specific `commit:<hash>`)
   - Default: if there are staged/unstaged changes, use local; otherwise use pushed

2. **Read the full diff** and identify changed files

3. **Dispatch `reviewer` agents** in parallel across the changed files (one agent is enough for a small diff):
   - Each agent reads the changed files in full (not just the diff) for context
   - Each agent focuses on its assigned files

4. **Categorize findings** as Critical / Important / Minor, using the priority order in the `reviewer` agent definition.

5. **Report** with:
   - Summary: one sentence on overall change quality
   - Issues grouped by severity, each with `file:line` reference and explanation
   - If no issues found, say so — don't manufacture feedback

## Rules

- **No style nitpicks on unchanged code**: Only review what was actually changed
- **Context matters**: Read surrounding code to understand intent before flagging issues
