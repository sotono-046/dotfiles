# Sotono's Dotfiles

## 対応環境

| OS | インストーラー | 配信するもの |
| --- | --- | --- |
| macOS | `./install.sh` | 依存ツール、zsh、starship、Herdr、ccstatusline、エージェント設定 |
| Ubuntu（WSL を含む） | `./install.sh` | macOS と同じ。依存ツールの前に apt で zsh と Homebrew の前提パッケージを入れる |
| Windows | `install.ps1` | starship、ccstatusline、エージェント設定。zsh と Herdr の設定は配信しない |

エージェント設定は Claude Code / Codex / Cursor / Gemini / Pi に配信します。`Brewfile` と `raycast/` は macOS 専用で、インストーラーは読みません。

## macOS / Ubuntu / WSL

`./install.sh` で依存ツールの導入と設定の symlink 配信を行います。設定だけを反映する場合は `./install.sh --links-only`、エージェント設定だけなら `./install.sh --agent-only` を使います。先に `--dry-run` を付けると変更予定を確認できます。

Ubuntu では次の点が macOS と異なります。

- 依存ツールの導入時に、`build-essential`、`procps`、`curl`、`file`、`git`、`zsh` のうち未導入のものを `sudo apt-get` で入れます。Homebrew は `/home/linuxbrew/.linuxbrew` に入ります。
- ログインシェルは変更しません。zsh に切り替える場合は、完了時に表示される `chsh -s ...` を実行してください。
- 必須スキルの hook は Python 3.11 以降を使います。Ubuntu 22.04 標準の Python 3.10 では Codex の設定を読めません。

`.zshrc` は clone 先を symlink の実体から求めるため、`~/dotfiles` 以外に clone しても動きます。リポジトリを探す場所が `~/Documents` と異なるマシンでは、`~/.zprofile` で `WORK_DIR` を export してください。

Git Bash、MSYS、Cygwin では `ln -s` が実体のコピーになるため、`install.sh` は実行を止めて `install.ps1` を案内します。

## Windows

PowerShell 7 と、symlink を作るための開発者モード（設定 > システム > 開発者向け）が必要です。管理者権限の PowerShell から実行する場合、開発者モードは不要です。

```powershell
winget install Microsoft.PowerShell Git.Git GitHub.cli Starship.Starship OpenJS.NodeJS.LTS Python.Python.3.13
winget install jqlang.jq junegunn.fzf BurntSushi.ripgrep.MSVC sharkdp.fd sharkdp.bat eza-community.eza ajeetdsouza.zoxide

pwsh -ExecutionPolicy Bypass -File .\install.ps1 -DryRun
pwsh -ExecutionPolicy Bypass -File .\install.ps1
```

エージェント設定だけなら `-AgentOnly`、スキルだけなら `-SkillsOnly`、必須スキルの hook だけなら `-HooksOnly` を付けます。依存ツールは導入しません。starship を PowerShell で使う場合は、`$PROFILE` に `Invoke-Expression (&starship init powershell)` を追加してください。

## 配信先とバックアップ

既存ファイルは `~/.local/state/dotfiles/backups/` に保全します。スキルの一覧と OS ごとの利用可否は [agent/skills/README.md](agent/skills/README.md)、必須スキルの hook は [agent/hooks/README.md](agent/hooks/README.md)、MCP サーバーの復元手順は [agent/mcp-servers.md](agent/mcp-servers.md) を参照してください。

## テスト

どのテストも一時ディレクトリを HOME として使い、実 HOME の設定は変更しません。

```bash
python3 -m unittest discover -s tests -p 'test_install.py'      # install.sh
python3 -m unittest discover -s tests -p 'test_zshrc.py'        # .zshrc と zsh/（zsh が必要）
python3 -m unittest discover -s tests -p 'test_install_ps1.py'  # install.ps1（pwsh がない環境では skip）
python3 -m unittest discover -s tests -p 'test_skills.py'       # スキルの frontmatter、参照先、一覧
python3 -m unittest discover -s tests -p 'test_required_skills.py'
```

`test_install_ps1.py` は、`install.sh --agent-only` と `install.ps1 -AgentOnly` が同じ symlink を作ることも確認します。配信先を増やすときは両方のインストーラーを更新してください。

## `./.vscode/launch.json`

- デバッグ用の設定ファイル
- `install.sh`をデバッグするための設定
