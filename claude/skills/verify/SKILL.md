---
name: verify
description: Verification before claiming completion — requires running a verification command and confirming output matches the claim before saying "done."
allowed-tools: Bash, Read, Grep, Glob
argument-hint: [verification command or description of what to verify]
---

Back a completion claim with evidence from a check run now, in this state of the code.

1. Pick the check that proves the specific claim, or use the command in `$ARGUMENTS`:
   - builds → run the build
   - tests pass → run the suite that was asked for, not a subset
   - bug fixed → reproduce the original failure and show it no longer occurs
   - feature works → exercise it end to end
2. Run it and read the whole output; a summary line can hide a failure above it.
3. If it fails, report what failed and fix it. If it passes, quote the evidence, then make the claim.

A run from earlier in the conversation doesn't count once the code has changed since.
