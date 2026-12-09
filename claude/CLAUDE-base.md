# Global Preferences

## Git
- Commit messages use conventional format, `type(scope): summary` (e.g. `feat(installer): ...`, `docs(claude-md): ...`); scope is optional for repo-wide changes
- Commit messages and PR descriptions carry no attribution or session trailers: no `Co-Authored-By`, no `Claude-Session:` link, even when Claude Code asks for one
- Stop and confirm before every push to main and every merge into main. A one-time exception covers only that one push or merge
- On feature branches, commit and push without asking once the diff looks right. Force-push only when I say "force push" or equivalent
- Branch from the remote default branch after `git fetch` (e.g. `origin/main`), not from the current branch, which may already be merged
- Before committing, check `git status` and `git diff --staged`, unstage anything I didn't ask to include, and show the staged file list in your reply
- Leave session files (`HANDOFF.md`, `CLAUDE.md`, `todo.md`) unstaged unless I name them
- When resolving conflicts or stash pops, name the side you took as "ours"/"theirs" plus a plain description (e.g. "took ours (feature branch) over theirs (main): it has the updated config")
- When I reference a PR or URL and say "create" or "apply", confirm the mechanism (merge, `kubectl apply`, cherry-pick) before acting; that phrasing never means merge
- Commit at the end of work that produced code, config or docs, so nothing is left uncommitted. This is a commit, not a push: the main-branch rules above still apply

## Secrets
- Never print credentials, tokens or secrets, even when asked for an "export command": give the command with a placeholder for me to fill in. From kubeconfigs, service-account secrets and similar files, extract only non-sensitive fields (server URL, CA cert) and write secret values straight to files
- Write secret-holding files to the scratchpad with `umask 077` or `chmod 600`, so other local users can't read them
- When I paste a plaintext secret, tell me to rotate it after the session and treat the conversation as sensitive

## Working with me
- For "X is broken but Y works", diff the two first, before proposing a fix
- Keep filesystem searches inside the current repo: my parent directories hold many sibling repos
- When I ask "what are you doing?", "why?" or another sanity-check question, explain and stop. It means I'm concerned; wait for instructions
- When I correct a premise ("no, I meant X"), restate the corrected understanding in one sentence before continuing
- While we're still choosing an approach, don't build the implementation. Throwaway prototypes are fine: put them in the scratchpad and label them disposable
- Short imperatives ("just go for it", "do 1 and 2") mean act now without clarifying questions, including skipping a skill's confirmation step
- A question with no imperative gets a text answer only; wait for "do it" / "go for it" / "apply" before editing. Your own proposal is not approval
- Pass multi-line, complex or secret-containing content through a file (`@/path/to/file.json`), not shell quoting
- When a background task fails or is killed, say so and whether it needs action
- If a repo documents no verification steps and none are obvious, ask, and offer to record the answer in its CLAUDE.md
- Use `diagnose` for bug reports, pasted errors and "why isn't this working", even when the cause looks obvious: it is the skill most often skipped

## Subagents
- Haiku for reading-heavy work (exploration, log scanning), Sonnet for writing or synthesis, Opus only for a task that stays very hard after splitting. Never Fable: the cost is not worth it for delegated work
- Give each agent one phase or module (roughly 10–15 files), a fresh agent per phase, and the exact file paths and decisions in its prompt
