# スキル一覧

`install.sh` と `install.ps1` は、このディレクトリのうち `SKILL.md` を持つものを Claude Code / Codex / Cursor / Gemini / Pi のスキル置き場へ symlink します。`.system/` は Codex 用の写しで、Codex にだけコピーします。

スキルを追加・削除したら下の表も更新してください。`python3 -m unittest discover -s tests -p 'test_skills.py'` が、表とディレクトリの一致、frontmatter、`SKILL.md` から参照する同梱ファイルの存在を確認します。

## 一覧

「起動」の「明示」は、名前を出して頼まれたときだけ使うと説明文に書いてあるスキルです。「必要なもの」は、同梱スクリプトと本文が前提にしているアプリやコマンドです。

| スキル | 用途 | 起動 | 必要なもの | 使える OS |
| --- | --- | --- | --- | --- |
| `ai-slide-review` | スライドの AI 製らしいクセを点検して直す | 明示 | なし | すべて |
| `apple-container` | Apple の `container` CLI をディスク使用量の上限つきで操作する | 自動 | Apple `container`、launchd | macOS |
| `design` | UI の方向性、余白、グリッドを設計し、shadcn 互換の部品を選ぶ | 自動 | python3、node、shadcn MCP。グリッド検証には Chrome と `puppeteer-core` | すべて |
| `eagle-skill` | Eagle の素材を検索、整理、タグ付けする | 自動 | Eagle アプリ、node | macOS、Windows |
| `empirical-prompt-tuning` | スキルやプロンプトを実証評価、または静的に整合チェックする | 自動 | なし | すべて |
| `explainer-tuning` | コードや処理の解説を、非技術者が追える資料に調整する | 自動 | `explainer` スキル、`yomiyasu` | すべて |
| `git-ops` | commit、push、日本語の PR 作成を安全に行う | 自動 | git、gh | すべて |
| `herdr` | Herdr の workspace、tab、pane、agent を CLI で操作する | 自動 | Herdr、zsh、jq、python3。Workboard には bun | Herdr と zsh が動く環境 |
| `ip-as-logo` | 単純でかわいい正方形のキャラクター画像を作る | 自動 | 画像生成 | すべて |
| `issue-task-dispatch` | 合意したタスクを Issue に記録し、Ubuntu 上のエージェントへ分配する | 自動 | gh、Tailscale でつながる Ubuntu | 司令側は問わない |
| `kiyama-todo-update` | kiyama-backoffice の管理 HTML を作り直す | 明示 | kiyama-backoffice の checkout、python3 | すべて |
| `landing-page-design` | ランディングページの構成、コピー、見た目の規則を決める | 自動 | なし | すべて |
| `plan-digger` | 計画や SOW を複数の観点から読み取り専用でレビューする | 自動 | なし | すべて |
| `poteto-mode` | Codex の `$poteto-mode`、Claude Code と Pi の `/poteto-mode` で公式スキルを呼ぶ | 明示 | pstack、python3 | macOS、Linux |
| `pr-visual-preview` | PR で表示が変わるページだけをローカルで見られるようにする | 自動 | 対象プロジェクトの開発サーバー | すべて |
| `presentation-design` | 発表とスライドを構成から質疑応答まで設計する | 明示 | なし | すべて |
| `project-orchestration` | プロジェクトの相談と決定を Markdown に残し、作業を分担する | 自動 | python3、ノートの保存先 | すべて |
| `qwen-ui` | Windows の Qwen に画像とルールを渡し、UI の HTML 案を受け取って確認する | 明示 | ペアリング済みの Orca、`~/LocalLLM/orca-ui.py`、python3 | macOS、Ubuntu |
| `rex-team` | Rexで人事・PM・実行役を配置し、作業の進捗と成果を管理する | 自動 | Rex、less、Codexなどの対話型CLI | macOS、Linux |
| `review-go-nogo` | レビュー指摘を実害と証拠で GO/NO-GO に分ける | 自動 | なし | すべて |
| `technical-infographic` | 技術や概念を初心者向けの縦長の図解にする | 自動 | なし | すべて |
| `ui-screenshot` | UI 変更の実画面を撮影、比較し、PR に添付する | 自動 | ブラウザー操作の手段、gh | すべて |
| `workflow-review` | 業務フローの Before/After を HTML にし、コメントを共有 DB に保存する | 自動 | node、python3 | すべて |
| `yomiyasu` | AI が書いた日本語を推敲する | 明示 | Python（`python3`、`python`、`py -3` の順に試す） | すべて |

「使える OS」は同梱スクリプトと本文の記述から判断したもので、Ubuntu と Windows で各スキルを実際に動かして確かめてはいません。

## 既知の問題

- `eagle-skill` は frontmatter の `name` が `eagle` で、ディレクトリ名と異なります。Claude Code ではディレクトリ名、Codex では `name` がスキル名になるため、同じスキルが2つの名前で呼ばれます。
- `explainer-tuning` が前提にする `explainer` はこのリポジトリにありません。`~/.codex/skills/explainer` は参照先のない symlink です（2026-12-03 時点の Mac）。
- `pr-visual-preview/references/recorded-workflow.md` と `project-orchestration/references/project-notes.md` には `/Users/sotono/...` の絶対パスがあります。ほかのマシンではそのパスを読み替える必要があります。
- `kiyama-todo-update` は1つのプロジェクト専用ですが、全ランタイム、全マシンに配信されます。
- `design` と `landing-page-design` は UI 作業でどちらも自動で選ばれ、規則が食い違います。`design` は既存のコンポーネントとトークンに合わせます。`landing-page-design` は dashboards を含むすべての Web UI を対象にし、Inter などのフォントを禁止しています。
- `empirical-prompt-tuning` の `README.md` には取り込み元（mizchi/skills）の説明が残り、書き直した `SKILL.md` と合いません。ルートの `apm.yml` も取り込み元への依存を宣言したままです。`apm install` で `SKILL.md` が上書きされるかは未確認です。
- `git-ops` と `ui-screenshot` は `gh --attach` の手順をそれぞれ持っています。片方を直したら、もう片方も確かめてください。
- `herdr/scripts/test_create_pair.py` は `/opt/homebrew/bin` と `/bin/zsh` を直書きしています。Ubuntu では未実行です。
- 作業の分担を扱うスキルが3つあります（`herdr`、`project-orchestration`、`issue-task-dispatch`）。使う基盤は違いますが、分解、依頼、成果確認の手順は重なります。
- `yomiyasu` と `ip-as-logo` は公式版の写しです。このリポジトリでは編集せず、公式の更新を取り込みます。
