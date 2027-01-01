#!/usr/bin/env bash
set -euo pipefail

# WSL reports Linux and is handled as linux.
case "$(uname -s)" in
  Darwin) PLATFORM="macos" ;;
  Linux) PLATFORM="linux" ;;
  MINGW*|MSYS*|CYGWIN*) PLATFORM="windows" ;;
  *) PLATFORM="unknown" ;;
esac
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_HOME="${DOTFILES_TARGET_HOME:-$HOME}"
MODE="full"
DRY_RUN=0
PREPARE_REPLACING=0
SKILL_SOURCE="$SCRIPT_DIR/agent/skills"

usage() {
  cat <<'EOF'
Usage: ./install.sh [--links-only | --agent-only | --skills-only | --hooks-only] [--dry-run]

  --links-only  Skip dependency installation and install all managed links.
  --agent-only  Skip dependencies and install only agent configuration/skills.
  --skills-only Sync skills and Pi prompt links without changing agent settings or dotfiles.
  --hooks-only  Merge mandatory-skill hooks and install the Pi extension only.
  --dry-run     Print planned dependency/link operations without changing files.

Set DOTFILES_TARGET_HOME to test link installation outside the current HOME.

Supported: macOS and Linux (Ubuntu, WSL). On native Windows run install.ps1 from PowerShell 7.
EOF
}

log() {
  printf '==> %s\n' "$*"
}

warn() {
  printf 'WARN: %s\n' "$*" >&2
}

path_exists() {
  [ -e "$1" ] || [ -L "$1" ]
}

normalize_absolute_path() {
  local raw="$1"
  local part result
  local depth=0
  local -a parts=()
  local -a normalized=()

  IFS='/' read -r -a parts <<< "$raw"
  for part in "${parts[@]}"; do
    case "$part" in
      ''|.) continue ;;
      ..)
        if [ "$depth" -gt 0 ]; then
          depth=$((depth - 1))
          unset "normalized[$depth]"
        fi
        ;;
      *)
        normalized[depth]="$part"
        depth=$((depth + 1))
        ;;
    esac
  done

  result="/"
  for part in "${normalized[@]}"; do
    if [ "$result" = "/" ]; then
      result="/$part"
    else
      result="$result/$part"
    fi
  done
  printf '%s\n' "$result"
}

canonicalize_directory_path() {
  local input="$1"
  local probe="$input"
  local leaf parent suffix=""
  local canonical_base

  # Parent traversal can change meaning across symlinked ancestors (for example,
  # macOS /tmp). Reject it instead of guessing which path a later write uses.
  case "$input" in
    */../*|*/..) return 1 ;;
  esac

  while [ "$probe" != "/" ] && [ "${probe%/}" != "$probe" ]; do
    probe="${probe%/}"
  done

  while ! path_exists "$probe"; do
    [ "$probe" != "/" ] || return 1
    leaf="${probe##*/}"
    parent="${probe%/*}"
    [ -n "$parent" ] || parent="/"
    if [ -n "$leaf" ]; then
      suffix="$leaf${suffix:+/$suffix}"
    fi
    probe="$parent"
    while [ "$probe" != "/" ] && [ "${probe%/}" != "$probe" ]; do
      probe="${probe%/}"
    done
  done

  canonical_base="$(cd -P -- "$probe" 2>/dev/null && pwd -P)" || return 1
  normalize_absolute_path "$canonical_base${suffix:+/$suffix}"
}

run_cmd() {
  if [ "$DRY_RUN" -eq 1 ]; then
    printf 'DRY-RUN:'
    printf ' %q' "$@"
    printf '\n'
    return 0
  fi
  "$@"
}

parse_args() {
  local selected_mode=""
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --links-only)
        if [ -n "$selected_mode" ]; then
          printf 'Only one of --links-only, --agent-only, and --skills-only may be used.\n' >&2
          exit 2
        fi
        selected_mode="links"
        MODE="links"
        ;;
      --agent-only)
        if [ -n "$selected_mode" ]; then
          printf 'Only one of --links-only, --agent-only, and --skills-only may be used.\n' >&2
          exit 2
        fi
        selected_mode="agent"
        MODE="agent"
        ;;
      --skills-only)
        if [ -n "$selected_mode" ]; then
          printf 'Only one of --links-only, --agent-only, and --skills-only may be used.\n' >&2
          exit 2
        fi
        selected_mode="skills"
        MODE="skills"
        ;;
      --hooks-only)
        if [ -n "$selected_mode" ]; then
          printf 'Only one installation mode may be used.\n' >&2
          exit 2
        fi
        selected_mode="hooks"
        MODE="hooks"
        ;;
      --dry-run)
        DRY_RUN=1
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        printf 'Unknown option: %s\n' "$1" >&2
        usage >&2
        exit 2
        ;;
    esac
    shift
  done

  case "$DOTFILES_HOME" in
    /*) ;;
    *)
      printf 'DOTFILES_TARGET_HOME must be an absolute path: %s\n' "$DOTFILES_HOME" >&2
      exit 2
      ;;
  esac
  local canonical_home
  if ! canonical_home="$(canonicalize_directory_path "$DOTFILES_HOME")"; then
    printf 'DOTFILES_TARGET_HOME must resolve to a directory path: %s\n' "$DOTFILES_HOME" >&2
    exit 2
  fi
  if [ "$canonical_home" = "/" ]; then
    printf 'DOTFILES_TARGET_HOME must not resolve to /.\n' >&2
    exit 2
  fi
}

next_backup_path() {
  local path="$1"
  local relative base
  case "$path" in
    "$DOTFILES_HOME"/*) relative="${path#"$DOTFILES_HOME"/}" ;;
    *) warn "Refusing to back up a path outside target home: $path"; return 1 ;;
  esac
  # Keep backups outside runtime discovery roots, including skills and agents.
  base="$DOTFILES_HOME/.local/state/dotfiles/backups/${relative}.dotbackup.$(date +%Y%m%d%H%M%S)"
  local candidate="$base"
  local suffix=1
  while path_exists "$candidate"; do
    candidate="${base}.${suffix}"
    suffix=$((suffix + 1))
  done
  printf '%s\n' "$candidate"
}

backup_path() {
  local path="$1"
  if ! path_exists "$path"; then
    return 0
  fi
  local backup
  backup="$(next_backup_path "$path")"
  log "Backing up $path to $backup"
  run_cmd mkdir -p "$(dirname "$backup")"
  run_cmd mv "$path" "$backup"
}

safe_unlink() {
  local path="$1"
  if [ ! -L "$path" ]; then
    return 0
  fi
  log "Unlinking managed symlink: $path"
  run_cmd unlink "$path"
}

link_path() {
  local src="$1"
  local dest="$2"
  if ! path_exists "$src"; then
    warn "Missing source: $src"
    return 0
  fi
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    log "Already linked: $dest"
    return 0
  fi
  if path_exists "$dest"; then
    backup_path "$dest"
  fi
  run_cmd mkdir -p "$(dirname "$dest")"
  run_cmd ln -s "$src" "$dest"
  log "Linked $dest -> $src"
}

remove_managed_link() {
  local dest="$1"
  local expected="$2"
  if [ ! -L "$dest" ]; then
    if path_exists "$dest"; then
      log "Preserving user-owned path: $dest"
    fi
    return 0
  fi
  if [ "$(readlink "$dest")" = "$expected" ]; then
    safe_unlink "$dest"
  else
    log "Preserving non-managed symlink: $dest"
  fi
}

prepare_real_directory() {
  local dest="$1"
  local managed_whole_link="$2"
  PREPARE_REPLACING=0
  if [ -L "$dest" ]; then
    PREPARE_REPLACING=1
    if [ "$(readlink "$dest")" = "$managed_whole_link" ]; then
      safe_unlink "$dest"
    else
      backup_path "$dest"
    fi
  elif path_exists "$dest" && [ ! -d "$dest" ]; then
    PREPARE_REPLACING=1
    backup_path "$dest"
  elif [ ! -d "$dest" ]; then
    PREPARE_REPLACING=1
  fi
  if [ "$PREPARE_REPLACING" -eq 1 ]; then
    run_cmd mkdir -p "$dest"
  fi
}

relocate_skill_backups() {
  local skills_home="$1"
  local skip_scan="$2"
  [ "$skip_scan" -eq 0 ] || return 0
  local existing
  # Only legacy top-level installer backups with a skill entrypoint are moved.
  # Do not walk user skill contents or other directories under the home.
  for existing in "$skills_home"/*.dotbackup.* "$skills_home"/.*.dotbackup.*; do
    [ -f "$existing/SKILL.md" ] || continue
    backup_path "$existing"
  done
}

remove_stale_skill_links() {
  local skills_home="$1"
  local skip_scan="$2"
  if [ "$skip_scan" -eq 1 ]; then
    return 0
  fi
  local existing name target
  for existing in "$skills_home"/* "$skills_home"/.*; do
    path_exists "$existing" || continue
    name="$(basename "$existing")"
    case "$name" in
      .|..|.system|*.dotbackup.*) continue ;;
    esac
    [ -L "$existing" ] || continue
    target="$(readlink "$existing")"
    case "$target" in
      "$SKILL_SOURCE"/*)
        if [ ! -f "$SKILL_SOURCE/$name/SKILL.md" ]; then
          safe_unlink "$existing"
        fi
        ;;
    esac
  done
}

bootstrap_codex_system() {
  local skills_home="$1"
  local parent_replaced="$2"
  local source_system="$SKILL_SOURCE/.system"
  local dest_system="$skills_home/.system"
  if [ ! -d "$source_system" ]; then
    warn "Codex system skill snapshot is unavailable: $source_system"
    return 0
  fi
  if [ "$DRY_RUN" -eq 1 ] && [ "$parent_replaced" -eq 1 ]; then
    run_cmd cp -R "$source_system" "$dest_system"
    return 0
  fi
  if [ -d "$dest_system" ] && [ ! -L "$dest_system" ]; then
    log "Preserving Codex-owned system skills: $dest_system"
    return 0
  fi
  if [ -L "$dest_system" ] && [ "$(readlink "$dest_system")" = "$source_system" ]; then
    safe_unlink "$dest_system"
  elif path_exists "$dest_system"; then
    backup_path "$dest_system"
  fi
  run_cmd cp -R "$source_system" "$dest_system"
  log "Bootstrapped Codex-owned system skills: $dest_system"
}

install_skill_links() {
  local skills_home="$1"
  local runtime="$2"
  prepare_real_directory "$skills_home" "$SKILL_SOURCE"
  local parent_replaced="$PREPARE_REPLACING"
  relocate_skill_backups "$skills_home" "$parent_replaced"
  remove_stale_skill_links "$skills_home" "$parent_replaced"

  local skill_src name
  for skill_src in "$SKILL_SOURCE"/* "$SKILL_SOURCE"/.*; do
    [ -d "$skill_src" ] || continue
    [ -f "$skill_src/SKILL.md" ] || continue
    name="$(basename "$skill_src")"
    # Pi uses a prompt because its pstack package can provide the same skill.
    if [ "$name" = poteto-mode ] && [ "$runtime" != claude ] && [ "$runtime" != codex ]; then
      continue
    fi
    case "$name" in
      .|..|.system|*.dotbackup.*) continue ;;
    esac
    if [ "$DRY_RUN" -eq 1 ] && [ "$parent_replaced" -eq 1 ]; then
      run_cmd ln -s "$skill_src" "$skills_home/$name"
      continue
    fi
    link_path "$skill_src" "$skills_home/$name"
  done

  if [ "$runtime" = "codex" ]; then
    bootstrap_codex_system "$skills_home" "$parent_replaced"
  fi
}

install_linux_prerequisites() {
  # Homebrew on Linux needs a compiler toolchain. zsh comes from apt because chsh
  # only accepts shells listed in /etc/shells, which a Homebrew zsh is not.
  if ! command -v apt-get >/dev/null 2>&1; then
    warn "apt-get not found; install zsh and Homebrew's Linux requirements yourself"
    return 0
  fi
  local -a missing=()
  local package
  for package in build-essential procps curl file git zsh; do
    dpkg -s "$package" >/dev/null 2>&1 || missing+=("$package")
  done
  [ "${#missing[@]}" -gt 0 ] || return 0
  log "Installing apt packages: ${missing[*]}"
  if [ "$(id -u)" -eq 0 ]; then
    apt-get update
    apt-get install -y "${missing[@]}"
  else
    sudo apt-get update
    sudo apt-get install -y "${missing[@]}"
  fi
}

load_brew_shellenv() {
  local brew_bin
  for brew_bin in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    if [ -x "$brew_bin" ]; then
      eval "$("$brew_bin" shellenv)"
      return 0
    fi
  done
  return 0
}

install_dependencies() {
  if [ "$PLATFORM" = "linux" ]; then
    install_linux_prerequisites
  fi

  # A fresh Linux shell has Homebrew installed but not on PATH until .zshrc is linked.
  command -v brew >/dev/null 2>&1 || load_brew_shellenv
  if ! command -v brew >/dev/null 2>&1; then
    echo "Installing Homebrew..."
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    load_brew_shellenv
  fi

  if [ ! -d "$HOME/.oh-my-zsh" ]; then
    echo "Installing oh-my-zsh..."
    sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --unattended || true
  fi

  local brew_formulae=(starship git gh jq fzf ripgrep fd bat eza zoxide node)
  local formula
  for formula in "${brew_formulae[@]}"; do
    if ! brew list --formula "$formula" >/dev/null 2>&1; then
      echo "Installing $formula..."
      brew install "$formula" || true
    fi
  done

  if ! command -v claude >/dev/null 2>&1; then
    echo "Installing Claude Code..."
    if command -v npm >/dev/null 2>&1; then
      npm install -g @anthropic-ai/claude-code || true
    else
      warn "npm not found, skipping Claude Code install"
    fi
  fi

  if ! command -v ccstatusline >/dev/null 2>&1; then
    echo "Installing ccstatusline..."
    if command -v npm >/dev/null 2>&1; then
      npm install -g ccstatusline || true
    else
      warn "npm not found, skipping ccstatusline install"
    fi
  fi

  local login_shell="${SHELL:-}"
  if [ "$PLATFORM" = "linux" ] && [ "${login_shell##*/}" != "zsh" ] && command -v zsh >/dev/null 2>&1; then
    log "zsh is not your login shell. To switch: chsh -s $(command -v zsh)"
  fi

}

install_base_links() {
  local links=(
    ".zshrc:$DOTFILES_HOME/.zshrc"
    "starship.toml:$DOTFILES_HOME/.config/starship.toml"
    "herdr/config.toml:$DOTFILES_HOME/.config/herdr/config.toml"
    "ccstatusline.json:$DOTFILES_HOME/.config/ccstatusline/settings.json"
  )
  local item
  for item in "${links[@]}"; do
    link_path "$SCRIPT_DIR/${item%%:*}" "${item#*:}"
  done
}

install_agent_links() {
  remove_managed_link "$DOTFILES_HOME/.claude/commands" "$SCRIPT_DIR/agent/commands"
  remove_managed_link "$DOTFILES_HOME/.codex/prompts" "$SCRIPT_DIR/agent/commands"
  remove_managed_link "$DOTFILES_HOME/.claude/hooks" "$SCRIPT_DIR/agent/hooks"

  local links=(
    "agent/CLAUDE.md:$DOTFILES_HOME/.claude/CLAUDE.md"
    "agent/AGENTS.md:$DOTFILES_HOME/.codex/AGENTS.md"
    "agent/AGENTS.md:$DOTFILES_HOME/.gemini/GEMINI.md"
    "agent/AGENTS.md:$DOTFILES_HOME/.pi/agent/AGENTS.md"
    "agent/pi-pstack-models.md:$DOTFILES_HOME/.pi/agent/pstack-models.md"
    "agent/agents:$DOTFILES_HOME/.claude/agents"
    "agent/settings.json:$DOTFILES_HOME/.claude/settings.json"
  )
  local item
  for item in "${links[@]}"; do
    link_path "$SCRIPT_DIR/${item%%:*}" "${item#*:}"
  done

  install_all_skill_links
}

install_pi_prompt_links() {
  local prompt_src
  for prompt_src in "$SCRIPT_DIR/agent/prompts"/*.md; do
    [ -f "$prompt_src" ] || continue
    link_path "$prompt_src" "$DOTFILES_HOME/.pi/agent/prompts/$(basename "$prompt_src")"
  done
}

install_all_skill_links() {
  install_skill_links "$DOTFILES_HOME/.claude/skills" claude
  install_skill_links "$DOTFILES_HOME/.codex/skills" codex
  install_skill_links "$DOTFILES_HOME/.cursor/skills" cursor
  install_skill_links "$DOTFILES_HOME/.gemini/skills" gemini
  install_skill_links "$DOTFILES_HOME/.pi/agent/skills" pi
  install_pi_prompt_links
}

main() {
  parse_args "$@"
  if [ "$PLATFORM" = "windows" ]; then
    # ln -s copies files under Git Bash/MSYS/Cygwin, so every rerun would back up its own output.
    printf 'install.sh cannot create real symlinks under Git Bash, MSYS, or Cygwin.\n' >&2
    printf 'Run install.ps1 from PowerShell 7, or run install.sh inside WSL.\n' >&2
    exit 2
  fi
  log "mode=$MODE platform=$PLATFORM target_home=$DOTFILES_HOME dry_run=$DRY_RUN"

  if [ "$MODE" = "hooks" ]; then
    local -a hook_args=(install --home "$DOTFILES_HOME")
    if [ "$DRY_RUN" -eq 1 ]; then
      hook_args+=(--dry-run)
    fi
    python3 "$SCRIPT_DIR/agent/hooks/required-skills.py" "${hook_args[@]}"
    return
  fi

  if [ "$MODE" = "full" ]; then
    if [ "$DRY_RUN" -eq 1 ]; then
      if [ "$PLATFORM" = "linux" ]; then
        log "Would install apt prerequisites (build-essential, zsh, ...) when missing"
      fi
      log "Would install Homebrew, CLI dependencies, and oh-my-zsh"
    else
      install_dependencies
    fi
  fi

  if [ "$MODE" = "skills" ]; then
    install_all_skill_links
  else
    if [ "$MODE" != "agent" ]; then
      install_base_links
    fi
    install_agent_links
  fi

  log "Install completed"
  if [ "$MODE" = "full" ] || [ "$MODE" = "links" ]; then
    log "Restart your terminal or run: source $DOTFILES_HOME/.zshrc"
  fi
}

main "$@"
