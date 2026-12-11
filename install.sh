#!/usr/bin/env bash
set -euo pipefail

# Works in both bash and zsh — but runs under bash via the shebang
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CLAUDE_DIR="$HOME/.claude"

NO_PROMPT=false
if [[ "${1:-}" == "--no-prompt" ]]; then
  NO_PROMPT=true
fi

echo "=== Claude Code Configuration Installer ==="
echo "Source:  $SCRIPT_DIR"
echo "Target:  $CLAUDE_DIR"
echo

# --- Detect OS ---
detect_os() {
  case "$(uname -s)" in
    Darwin)  echo "macos" ;;
    Linux)
      # Check if running under WSL
      if grep -qiE '(microsoft|wsl)' /proc/version 2>/dev/null; then
        echo "windows"
      else
        echo "linux"
      fi
      ;;
    MINGW*|MSYS*|CYGWIN*)
      echo "windows"
      ;;
    *)
      echo "linux"  # default fallback
      ;;
  esac
}

DETECTED_OS="$(detect_os)"
echo "Detected OS: $DETECTED_OS"
echo

# --- Detect user's shell ---
detect_user_shell() {
  local user_shell
  user_shell="$(basename "${SHELL:-/bin/bash}")"
  case "$user_shell" in
    zsh)  echo "zsh" ;;
    bash) echo "bash" ;;
    *)    echo "bash" ;;  # fallback
  esac
}

USER_SHELL="$(detect_user_shell)"
case "$USER_SHELL" in
  zsh)  RC_FILE="$HOME/.zshrc" ;;
  bash) RC_FILE="$HOME/.bashrc" ;;
esac
echo "Detected shell: $USER_SHELL (rc file: $RC_FILE)"
echo

# --- Backup existing config ---
# Skip backup when current config is byte-identical to the most recent snapshot
# (autoupdate fires on every shell start, so most installs are no-ops). Keep
# only the BACKUP_KEEP most recent snapshots; older ones are pruned.
BACKUP_FILES=(settings.json CLAUDE.md CLAUDE-managed.md statusline-command.sh)
BACKUP_KEEP=5

EXISTING_BACKUPS=()
for d in "$CLAUDE_DIR"/backup-*; do
  [ -d "$d" ] && EXISTING_BACKUPS+=("$d")
done

NEED_BACKUP=false
for f in "${BACKUP_FILES[@]}"; do
  [ -f "$CLAUDE_DIR/$f" ] && { NEED_BACKUP=true; break; }
done

if [ "$NEED_BACKUP" = true ]; then
  SKIP_BACKUP=false
  if [ "${#EXISTING_BACKUPS[@]}" -gt 0 ]; then
    LATEST="${EXISTING_BACKUPS[${#EXISTING_BACKUPS[@]}-1]}"
    SKIP_BACKUP=true
    for f in "${BACKUP_FILES[@]}"; do
      current="$CLAUDE_DIR/$f"
      previous="$LATEST/$f"
      if [ -f "$current" ] && [ -f "$previous" ]; then
        cmp -s "$current" "$previous" || { SKIP_BACKUP=false; break; }
      elif [ -f "$current" ] || [ -f "$previous" ]; then
        SKIP_BACKUP=false
        break
      fi
    done
  fi

  if [ "$SKIP_BACKUP" = true ]; then
    echo "✓ Config unchanged since $(basename "$LATEST") — skipping backup"
  else
    BACKUP="$CLAUDE_DIR/backup-$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing config to $BACKUP"
    mkdir -p "$BACKUP"
    for f in "${BACKUP_FILES[@]}"; do
      [ -f "$CLAUDE_DIR/$f" ] && cp "$CLAUDE_DIR/$f" "$BACKUP/"
    done
    EXISTING_BACKUPS+=("$BACKUP")
  fi

  if [ "${#EXISTING_BACKUPS[@]}" -gt "$BACKUP_KEEP" ]; then
    PRUNE_COUNT=$(( ${#EXISTING_BACKUPS[@]} - BACKUP_KEEP ))
    for ((i=0; i<PRUNE_COUNT; i++)); do
      rm -rf "${EXISTING_BACKUPS[$i]}"
    done
    echo "✓ Pruned $PRUNE_COUNT old backup(s), keeping $BACKUP_KEEP most recent"
  fi
  echo
fi

# --- Agent list (single source of truth for mkdir + cp loops below) ---
AGENTS=(
  dev
  qa
  reviewer
)

# --- Skill list (single source of truth for mkdir + cp loops below) ---
SKILLS=(
  k8s-force-cleanup
  k8s-list-ns-resources
  verify
  diagnose
  explore
  review
  tdd
  refine
  plan
  dev
  oneshot
  orchestrate
)

# --- Ensure directories exist ---
for skill in "${SKILLS[@]}"; do
  mkdir -p "$CLAUDE_DIR/skills/$skill"
done
for agent in "${AGENTS[@]}"; do
  mkdir -p "$CLAUDE_DIR/agents/$agent"
done
mkdir -p "$CLAUDE_DIR/scripts"

# --- Install CLAUDE.md (layered: managed + personal) ---
#
# Layout:
#   ~/.claude/CLAUDE-managed.md  — base + OS fragment, overwritten every install.
#   ~/.claude/CLAUDE.md          — user's personal file. Installer only ever
#                                  creates it (once) and ensures the @import
#                                  line is present on the first line. All other
#                                  edits belong to the user.
#
# The hash file tracks CLAUDE-managed.md so we can detect (for diagnostics) if
# someone has hand-edited it; CLAUDE.md itself is never drift-checked because
# it's owned by the user.
CLAUDE_BASE="$SCRIPT_DIR/claude/CLAUDE-base.md"
CLAUDE_OS="$SCRIPT_DIR/claude/CLAUDE-${DETECTED_OS}.md"

MANAGED_DST="$CLAUDE_DIR/CLAUDE-managed.md"
USER_DST="$CLAUDE_DIR/CLAUDE.md"
HASH_FILE="$CLAUDE_DIR/.claude-md-hash"
IMPORT_LINE='@~/.claude/CLAUDE-managed.md'

write_managed() {
  cat "$CLAUDE_BASE" > "$MANAGED_DST"
  [ -f "$CLAUDE_OS" ] && cat "$CLAUDE_OS" >> "$MANAGED_DST"
  shasum -a 256 "$MANAGED_DST" | awk '{print $1}' > "$HASH_FILE"
}

write_user_stub() {
  cat > "$USER_DST" <<EOF
$IMPORT_LINE

<!-- The line above imports shared rules managed by claude-config.
     Leave it in place — the installer will re-add it if removed.
     Add your personal global rules below. -->
EOF
}

# Idempotently ensure the @import line is present in CLAUDE.md.
# Prepends it if missing — no warning, just fixes it.
ensure_import_line() {
  if ! grep -qxF "$IMPORT_LINE" "$USER_DST" 2>/dev/null; then
    local tmp
    tmp="$(mktemp)"
    printf '%s\n\n' "$IMPORT_LINE" > "$tmp"
    cat "$USER_DST" >> "$tmp"
    mv "$tmp" "$USER_DST"
    echo "✓ Re-added missing @import line to ~/.claude/CLAUDE.md"
  fi
}

# Strip any line from CLAUDE.md that also appears verbatim in CLAUDE-managed.md.
# Empty lines are excluded from the strip set (every doc has blanks — an empty
# pattern line would make grep -Fx match every blank line in the target). Runs
# of 2+ blank lines left behind are collapsed into a single blank line so
# stripped sections don't leave visible gaps.
dedupe_user_from_managed() {
  [ -f "$MANAGED_DST" ] || return 0
  local patterns stripped_tmp before after stripped
  patterns="$(mktemp)"
  stripped_tmp="$(mktemp)"
  grep -v '^$' "$MANAGED_DST" > "$patterns" || true

  before="$(wc -l < "$USER_DST")"
  grep -vxFf "$patterns" "$USER_DST" > "$stripped_tmp" || true
  after="$(wc -l < "$stripped_tmp")"
  stripped=$(( before - after ))

  if [ "$stripped" -gt 0 ]; then
    # Collapse runs of blank lines left behind into a single blank line.
    awk 'BEGIN{blank=0} /^$/{blank++; if(blank<=1) print; next} {blank=0; print}' \
      "$stripped_tmp" > "$USER_DST"
    echo "✓ Removed $stripped duplicated managed line(s) from ~/.claude/CLAUDE.md"
  fi
  rm -f "$patterns" "$stripped_tmp"
}

if [ ! -f "$USER_DST" ]; then
  # Fresh install — no CLAUDE.md at all.
  write_managed
  write_user_stub
  echo "✓ Installed CLAUDE-managed.md ($DETECTED_OS variant)"
  echo "✓ Created ~/.claude/CLAUDE.md (personal file with @import)"
elif [ ! -f "$MANAGED_DST" ]; then
  # TODO(2026-07): delete this migration block once users are on the layered
  # layout. When this branch is removed, the if/elif/else collapses into just
  # the fresh-install and normal-update paths.
  # Migration from the old single-file layout. The existing CLAUDE.md used to
  # be the managed file; figure out whether it's clean (safe to replace with a
  # fresh stub) or has user edits (preserve it, just prepend the import).
  if [ -f "$HASH_FILE" ]; then
    stored_hash="$(cat "$HASH_FILE")"
    current_hash="$(shasum -a 256 "$USER_DST" | awk '{print $1}')"
    if [ "$stored_hash" = "$current_hash" ]; then
      # Clean old install: CLAUDE.md matches exactly what the old installer
      # wrote. Replace it with a fresh personal stub.
      write_managed
      write_user_stub
      echo "✓ Migrated to layered CLAUDE.md (managed + personal)"
    else
      # Old install with user edits. Preserve CLAUDE.md, write managed alongside,
      # prepend @import, and strip any lines that duplicate the managed content.
      write_managed
      ensure_import_line
      dedupe_user_from_managed
      echo "✓ Migrated to layered CLAUDE.md ($DETECTED_OS variant)"
    fi
  else
    # No hash file at all — very old install. Preserve, prepend import, dedupe.
    write_managed
    ensure_import_line
    dedupe_user_from_managed
    echo "✓ Migrated to layered CLAUDE.md ($DETECTED_OS variant)"
  fi
else
  # Normal update path: both files already exist in the new layout.
  write_managed
  ensure_import_line
  dedupe_user_from_managed
  echo "✓ Updated CLAUDE-managed.md ($DETECTED_OS variant)"
fi

# --- Install settings.json (replace __HOME__ placeholder) ---
sed "s|__HOME__|$HOME|g" "$SCRIPT_DIR/claude/settings.json" > "$CLAUDE_DIR/settings.json"
echo "✓ Installed settings.json (paths adjusted for $HOME)"

# --- Install statusline script ---
cp "$SCRIPT_DIR/claude/statusline-command.sh" "$CLAUDE_DIR/statusline-command.sh"
chmod +x "$CLAUDE_DIR/statusline-command.sh"
echo "✓ Installed statusline-command.sh"

# --- Install skills (whole directory: SKILL.md plus supporting files like workflows/) ---
for skill in "${SKILLS[@]}"; do
  rm -rf "$CLAUDE_DIR/skills/$skill"
  cp -R "$SCRIPT_DIR/claude/skills/$skill" "$CLAUDE_DIR/skills/$skill"
done
# Prune skills removed from the SKILLS array
for installed in "$CLAUDE_DIR/skills"/*/; do
  skill_name=$(basename "$installed")
  if [[ ! " ${SKILLS[*]} " =~ " ${skill_name} " ]]; then
    rm -rf "$installed"
    echo "✓ Pruned removed skill: $skill_name"
  fi
done
echo "✓ Installed custom skills"

# --- Install agents ---
for agent in "${AGENTS[@]}"; do
  cp "$SCRIPT_DIR/claude/agents/$agent.md" "$CLAUDE_DIR/agents/$agent.md"
done
# Prune agents removed from the AGENTS array
for installed in "$CLAUDE_DIR/agents"/*.md; do
  [ -f "$installed" ] || continue
  agent_name=$(basename "$installed" .md)
  if [[ ! " ${AGENTS[*]} " =~ " ${agent_name} " ]]; then
    rm -f "$installed"
    echo "✓ Pruned removed agent: $agent_name"
  fi
done
echo "✓ Installed agents (dev, qa, reviewer)"

# --- Install context-bar statusline ---
cp "$SCRIPT_DIR/claude/scripts/context-bar.sh" "$CLAUDE_DIR/scripts/context-bar.sh"
chmod +x "$CLAUDE_DIR/scripts/context-bar.sh"
echo "✓ Installed context-bar.sh"

# Remove the legacy shell cache timer (replaced by the cache-timer plugin)
if [ -f /tmp/claude-cache-timer.pid ]; then
  kill "$(cat /tmp/claude-cache-timer.pid 2>/dev/null)" 2>/dev/null || true
fi
rm -f "$CLAUDE_DIR/scripts/cache-timer-reset.sh" "$CLAUDE_DIR/scripts/cache-timer-play-sound.sh" \
      /tmp/claude-cache-timer.pid /tmp/claude-cache-timer.ts

# Remove legacy check-context.sh hook (replaced by Claude Code's built-in context warnings)
rm -f "$CLAUDE_DIR/scripts/check-context.sh"

# --- Install shell integration ---
# Symlink so edits in the repo take effect immediately (no re-install needed)
ln -sfn "$SCRIPT_DIR/shell/claude-shell.sh" "$HOME/.claude-shell.sh"
echo "✓ Linked ~/.claude-shell.sh → $SCRIPT_DIR/shell/claude-shell.sh"

# --- Add source line to the user's shell rc file ---
add_source_line() {
  local rc_file="$1"
  if [ -f "$rc_file" ]; then
    if ! grep -qF 'claude-shell.sh' "$rc_file" 2>/dev/null; then
      echo '' >> "$rc_file"
      echo '# Claude Code shell integration' >> "$rc_file"
      echo '[ -f ~/.claude-shell.sh ] && . ~/.claude-shell.sh' >> "$rc_file"
      echo "✓ Added source line to $rc_file"
    else
      echo "✓ $rc_file already sources claude-shell.sh"
    fi
  else
    # Create the rc file if it doesn't exist
    echo '# Claude Code shell integration' > "$rc_file"
    echo '[ -f ~/.claude-shell.sh ] && . ~/.claude-shell.sh' >> "$rc_file"
    echo "✓ Created $rc_file with source line"
  fi
}

add_source_line "$RC_FILE"

# --- Ensure bash login shells source ~/.bashrc ---
# Bash login shells (notably macOS Terminal, and any `bash -l` invocation) read
# ~/.bash_profile / ~/.bash_login / ~/.profile — but NOT ~/.bashrc. If none of
# those files sources ~/.bashrc, the source line we just added above never runs
# in a login shell, and `claude` / `c` / `ch` / `cs` silently fail to load.
ensure_bashrc_bridge() {
  local bridge_marker='# claude-config: source ~/.bashrc for login shells'
  local bridge_line='[ -f ~/.bashrc ] && . ~/.bashrc'

  # If any login rc file already sources ~/.bashrc, we're done.
  local f
  for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
    if [ -f "$f" ] && grep -qE '(^|[^#])[[:space:]]*(\.|source)[[:space:]]+("?(~|\$HOME)/\.bashrc"?|"?\$HOME/\.bashrc"?)' "$f" 2>/dev/null; then
      echo "✓ ~/.bashrc already sourced from $(basename "$f")"
      return 0
    fi
  done

  # Pick the first existing file in bash's login-rc precedence; create
  # ~/.bash_profile if none exist.
  local target=""
  for f in "$HOME/.bash_profile" "$HOME/.bash_login" "$HOME/.profile"; do
    if [ -f "$f" ]; then target="$f"; break; fi
  done
  target="${target:-$HOME/.bash_profile}"

  {
    [ -f "$target" ] && echo ''
    echo "$bridge_marker"
    echo "$bridge_line"
  } >> "$target"
  echo "✓ Added ~/.bashrc bridge to $(basename "$target") (login shells now load ~/.bashrc)"
}

if [[ "$USER_SHELL" == "bash" ]]; then
  ensure_bashrc_bridge
fi

# --- Autoupdate prompt (skip in non-interactive mode) ---
if [[ "$NO_PROMPT" == true ]]; then
  echo
  echo "=== Auto-update reinstall complete ==="
  exit 0
fi

echo
# Autoupdate state detection:
#   "current" = rc line exports CLAUDE_CONFIG_DIR before sourcing autoupdate.sh
#   "stale"   = rc line sources autoupdate.sh without CLAUDE_CONFIG_DIR (broke
#               under zsh because the script tried to self-locate via $0)
#   "old"     = inline function body appended to rc by pre-refactor installer
AUTOUPDATE_MARKER='claude/autoupdate.sh'
AUTOUPDATE_ENV_MARKER='CLAUDE_CONFIG_DIR='

has_current_autoupdate() {
  grep -qF "$AUTOUPDATE_MARKER" "$RC_FILE" 2>/dev/null && \
    grep -qF "$AUTOUPDATE_ENV_MARKER" "$RC_FILE" 2>/dev/null
}
has_stale_autoupdate() {
  grep -qF "$AUTOUPDATE_MARKER" "$RC_FILE" 2>/dev/null && \
    ! grep -qF "$AUTOUPDATE_ENV_MARKER" "$RC_FILE" 2>/dev/null
}
has_old_autoupdate() {
  grep -qF 'claude_config_autoupdate' "$RC_FILE" 2>/dev/null && \
    ! grep -qF "$AUTOUPDATE_MARKER" "$RC_FILE" 2>/dev/null
}

append_autoupdate_source() {
  {
    echo ''
    echo '# Claude Config auto-update'
    echo "[ -f \"$SCRIPT_DIR/claude/autoupdate.sh\" ] && CLAUDE_CONFIG_DIR=\"$SCRIPT_DIR\" . \"$SCRIPT_DIR/claude/autoupdate.sh\""
  } >> "$RC_FILE"
}

remove_old_inline_autoupdate() {
  sed -i.bak '/# Claude Config auto-update/,/^claude_config_autoupdate$/d' "$RC_FILE"
  rm -f "${RC_FILE}.bak"
}

remove_stale_autoupdate_source() {
  # Removes the comment + the sourcing line (portable BSD/GNU regex range).
  sed -i.bak '/# Claude Config auto-update/,/autoupdate\.sh/d' "$RC_FILE"
  rm -f "${RC_FILE}.bak"
}

ENABLE_AUTOUPDATE=""
if ! has_current_autoupdate && ! has_stale_autoupdate && ! has_old_autoupdate; then
  read -rp "Enable auto-updates for claude-config on shell startup? (y/N): " ENABLE_AUTOUPDATE
fi

if has_current_autoupdate; then
  echo "✓ Auto-update already configured in $RC_FILE"
elif has_stale_autoupdate; then
  remove_stale_autoupdate_source
  append_autoupdate_source
  echo "✓ Migrated auto-update line to pass CLAUDE_CONFIG_DIR (fixes zsh)"
elif has_old_autoupdate; then
  remove_old_inline_autoupdate
  append_autoupdate_source
  echo "✓ Migrated auto-update to sourced script in $RC_FILE"
elif [[ "$ENABLE_AUTOUPDATE" == [yY] || "$ENABLE_AUTOUPDATE" == [yY][eE][sS] ]]; then
  append_autoupdate_source
  echo "✓ Added auto-update to $RC_FILE (checks daily on shell startup)"
else
  echo "✓ Auto-update not enabled"
fi

# --- Install Claude Code plugins ---
echo
if command -v claude &>/dev/null; then
  echo "Installing plugins..."
  _install_plugin() {
    local pkg="$1" label="$2"
    local err
    # Test inside the if: under set -e a bare failing err=$(...) would end the script
    if err=$(claude plugin install "$pkg" 2>&1 >/dev/null); then
      echo "✓ Installed $label"
    elif grep -qi "already" <<<"$err"; then
      echo "✓ $label already installed"
    else
      echo "⊘ Failed to install $label"
      [ -n "$err" ] && echo "  $err"
    fi
  }
  _install_plugin playwright@claude-plugins-official "playwright plugin"
  # Listed in settings.json's extraKnownMarketplaces, but listing doesn't add it
  claude plugin marketplace add ykdojo/claude-code-tips >/dev/null 2>&1 || true
  _install_plugin dx@ykdojo "dx plugin"
  # This repo is a local marketplace; plugins are read straight from the clone
  claude plugin marketplace add "$SCRIPT_DIR" >/dev/null 2>&1 || true
  _install_plugin cache-timer@claude-config "cache-timer plugin"
else
  echo "⊘ claude CLI not found — install plugins manually after installing Claude Code:"
  echo "  claude plugin install playwright@claude-plugins-official"
  echo "  claude plugin install dx@ykdojo"
  echo "  claude plugin marketplace add $SCRIPT_DIR && claude plugin install cache-timer@claude-config"
fi

echo
echo "=== Installation complete ==="
echo
echo "Next steps:"
echo "  1. Restart your shell or run: source $RC_FILE"
if ! command -v claude &>/dev/null; then
  echo "  2. Install Claude Code: npm install -g @anthropic-ai/claude-code"
  echo "  3. Run the installer again to set up plugins"
fi
