# OSC無効化を最優先で実行
export STARSHIP_DISABLE_OSC=true

# Ghostty 等の macOS ターミナルは非 login shell のため .zprofile を明示的に読み込む
if [[ -z "${ZPROFILE_SOURCED:-}" && -f "$HOME/.zprofile" ]]; then
  ZPROFILE_SOURCED=1
  source "$HOME/.zprofile"
fi

# .zprofile で brew shellenv を読んでいない環境（Linux の Homebrew など）でも brew 配下のコマンドを使えるようにする
if (( ! $+commands[brew] )); then
  for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew /home/linuxbrew/.linuxbrew/bin/brew; do
    if [[ -x "$_brew" ]]; then
      eval "$("$_brew" shellenv)"
      break
    fi
  done
  unset _brew
fi

# Ghostty shell integration: Starship / SSH との競合を抑止
if [[ -n "${GHOSTTY_RESOURCES_DIR:-}" ]]; then
  # no-ssh-* が部分一致判定で効かず ssh ラッパーが有効になるため、ssh 関連文字列を除去
  _ghostty_features="${GHOSTTY_SHELL_FEATURES:-}"
  _ghostty_features="${_ghostty_features//no-ssh-env/}"
  _ghostty_features="${_ghostty_features//no-ssh-terminfo/}"
  _ghostty_features="${_ghostty_features//ssh-env/}"
  _ghostty_features="${_ghostty_features//ssh-terminfo/}"
  _ghostty_features="${(j:,:)${(s:,:)${_ghostty_features}//(#m)($|,|^)/}}"
  # PS1 書き換え・タイトル更新は Starship と競合しやすい
  [[ "$_ghostty_features" != *no-cursor* ]] && _ghostty_features="${_ghostty_features},no-cursor"
  [[ "$_ghostty_features" != *no-title* ]] && _ghostty_features="${_ghostty_features},no-title"
  export GHOSTTY_SHELL_FEATURES="$_ghostty_features"
  unset _ghostty_features

  if [[ -z "${SSH_CONNECTION:-}${SSH_TTY:-}" ]]; then
    ssh() { TERM=xterm-256color command ssh "$@"; }
  fi
fi

# SSH 先で xterm-ghostty terminfo が無いと vim 等が壊れる
if [[ -n "${SSH_CONNECTION:-}${SSH_TTY:-}" && "${TERM:-}" == xterm-ghostty ]]; then
  export TERM=xterm-256color
fi

# zshの基本設定
fpath=(~/.zfunc $fpath)
autoload -Uz compinit
compinit

# starship プロンプト（OSC無効化）
export STARSHIP_DISABLE_OSC=true
if (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi

ZSH_THEME="cloud"
# iTerm2 shell integration無効化（OSC出力を防ぐため）
# test -e "${HOME}/.iterm2_shell_integration.zsh" && source "${HOME}/.iterm2_shell_integration.zsh"

[[ "$TERM_PROGRAM" == "kiro" ]] && . "$(kiro --locate-shell-integration-path zsh)"
export PATH="$HOME/.local/bin:$PATH"
# OpenJDK（Homebrew で入れた環境だけ。prefix は Apple Silicon / Intel / Linux で異なる）
_openjdk="${HOMEBREW_PREFIX:-/opt/homebrew}/opt/openjdk"
if [[ -d "$_openjdk" ]]; then
  export PATH="$_openjdk/bin:$PATH"
  export CPPFLAGS="-I$_openjdk/include"
  export JAVA_HOME="$_openjdk"
fi
unset _openjdk

# bun completions
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# Added by Antigravity
export PATH="$HOME/.antigravity/antigravity/bin:$PATH"

# 作業ディレクトリ / リポジトリ / エージェント起動は zsh/ 配下に分割
# ~/.zshrc は symlink なので、実体の場所から dotfiles の clone 先を求める（~/dotfiles 以外でも動く）
export DOTFILES_ROOT="${${(%):-%N}:A:h}"
[[ -d "$DOTFILES_ROOT/zsh" ]] || DOTFILES_ROOT="$HOME/dotfiles"
for _zshrc_part in repo new agent; do
    [[ -f "$DOTFILES_ROOT/zsh/$_zshrc_part.zsh" ]] && source "$DOTFILES_ROOT/zsh/$_zshrc_part.zsh"
done
unset _zshrc_part


# Added by Devin
export PATH="$HOME/.codeium/windsurf/bin:$PATH"

# discord-ops MCP のトークンを読み込む（~/.discord-ops-env は git 管理外・600権限）
if [[ -f "$HOME/.discord-ops-env" ]]; then
  set -a
  source "$HOME/.discord-ops-env"
  set +a
fi

# Added by Antigravity IDE
export PATH="$HOME/.antigravity-ide/antigravity-ide/bin:$PATH"

# Added by cua-driver-rs installer — see https://github.com/trycua/cua
export PATH="$HOME/.local/bin:$PATH"

# >>> grok installer >>>
export PATH="$HOME/.grok/bin:$PATH"
fpath=(~/.grok/completions/zsh $fpath)
autoload -Uz compinit && compinit -C
# <<< grok installer <<<

# macOS の Tailscale はアプリ同梱の CLI を使う。Linux では PATH 上の tailscale をそのまま使う
if [[ -x /Applications/Tailscale.app/Contents/MacOS/Tailscale ]]; then
  alias tailscale="/Applications/Tailscale.app/Contents/MacOS/Tailscale"
fi
