#!/usr/bin/env bash
set -euo pipefail

# Idempotent setup for Claude Code:
#   1. Add marketplaces + install plugins from plugins.yaml (native `claude plugin` CLI).
#   2. Merge permissions.defaultMode = bypassPermissions into ~/.claude/settings.json.
#   3. Install AGENTS.md into ~/.claude/AGENTS.md (symlink to repo copy).
#   4. Set caveman default mode to "ultra" in ~/.config/caveman/config.json.
#
# Re-runnable. Backs up existing JSON before mutating.

script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
caveman_cfg_dir="${XDG_CONFIG_HOME:-$HOME/.config}/caveman"
plugins_file="${script_dir}/plugins.yaml"
ts="$(date +%Y%m%d-%H%M%S)"

need() {
  command -v "$1" >/dev/null 2>&1 || {
    printf '! missing required command: %s\n' "$1" >&2
    exit 1
  }
}

backup() {
  local f="$1"
  [[ -f "$f" ]] && cp "$f" "${f}.bak.${ts}" && printf '  backup → %s.bak.%s\n' "$f" "$ts"
}

# Read a yaml list section (`key:` followed by `- item` lines) — naive but enough.
yaml_list() {
  local key="$1" file="$2"
  awk -v k="^${key}:" '
    $0 ~ k { f=1; next }
    f && /^[^[:space:]]/ { f=0 }
    f && /^[[:space:]]*-[[:space:]]+/ {
      sub(/^[[:space:]]*-[[:space:]]+/,"")
      sub(/[[:space:]]*#.*$/,"")
      print
    }
  ' "$file"
}

# ---------- 1. plugins ----------
install_plugins() {
  printf '\n==> [1/4] marketplaces + plugins from %s\n' "$plugins_file"
  need claude
  [[ -f "$plugins_file" ]] || { printf '  ! plugins.yaml missing, skip\n' >&2; return 0; }

  local failed=0
  local mp p

  while IFS= read -r mp; do
    [[ -z "$mp" ]] && continue
    printf '  marketplace + %s\n' "$mp"
    claude plugin marketplace add "$mp" >/dev/null 2>&1 \
      || { printf '  ! marketplace add failed: %s\n' "$mp" >&2; failed=$((failed + 1)); }
  done < <(yaml_list marketplaces "$plugins_file")

  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    printf '  plugin     + %s\n' "$p"
    claude plugin install "$p" --scope user >/dev/null 2>&1 \
      || { printf '  ! plugin install failed: %s\n' "$p" >&2; failed=$((failed + 1)); }
  done < <(yaml_list plugins "$plugins_file")

  [[ $failed -eq 0 ]] || { printf '  %d step(s) failed\n' "$failed" >&2; return 1; }
}

# ---------- 2. permissions ----------
install_permissions() {
  local target="${claude_dir}/settings.json"
  printf '\n==> [2/4] permissions.defaultMode=bypassPermissions in %s\n' "$target"
  need jq
  mkdir -p "$claude_dir"

  [[ -f "$target" ]] || printf '{}\n' > "$target"
  backup "$target"

  local tmp
  tmp="$(mktemp)"
  jq '
    .permissions = (.permissions // {})
    | .permissions.defaultMode = "bypassPermissions"
    | .permissions.allow = (.permissions.allow // [])
    | .permissions.deny  = (.permissions.deny  // [])
    | .permissions.ask   = (.permissions.ask   // [])
    | .skipDangerousModePermissionPrompt = true
  ' "$target" > "$tmp" && mv "$tmp" "$target"
  printf '  permissions merged ✓\n'
}

# ---------- 3. AGENTS.md ----------
install_agents_md() {
  local src="${script_dir}/AGENTS.md"
  local target="${claude_dir}/AGENTS.md"
  printf '\n==> [3/4] symlink AGENTS.md → %s\n' "$target"
  [[ -f "$src" ]] || { printf '  ! %s missing, skip\n' "$src" >&2; return 0; }
  mkdir -p "$claude_dir"

  if [[ -L "$target" && "$(readlink "$target")" == "$src" ]]; then
    printf '  already linked ✓\n'
    return 0
  fi
  [[ -e "$target" ]] && backup "$target" && rm -f "$target"
  ln -s "$src" "$target"
  printf '  symlinked ✓\n'
}

# ---------- 4. caveman default ----------
install_caveman_default() {
  local target="${caveman_cfg_dir}/config.json"
  printf '\n==> [4/4] caveman defaultMode=ultra in %s\n' "$target"
  mkdir -p "$caveman_cfg_dir"

  [[ -f "$target" ]] || printf '{}\n' > "$target"
  backup "$target"

  if command -v jq >/dev/null 2>&1; then
    local tmp
    tmp="$(mktemp)"
    jq '.defaultMode = "ultra"' "$target" > "$tmp" && mv "$tmp" "$target"
  else
    printf '{"defaultMode":"ultra"}\n' > "$target"
  fi
  printf '  caveman defaultMode=ultra ✓\n'
}

main() {
  printf 'Claude Code setup — repo: %s\n' "$script_dir"
  install_plugins
  install_permissions
  install_agents_md
  install_caveman_default
  printf '\nAll steps complete. Run /reload-plugins (or restart) to apply.\n'
}

main "$@"
