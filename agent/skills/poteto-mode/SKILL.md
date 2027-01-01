---
name: poteto-mode
description: $poteto-mode または /poteto-mode と明示されたときに pstack の Poteto mode を適用する。
disable-model-invocation: true
---

# Poteto mode

この会話の必須スキルにある `[skill pstack:poteto-mode path=...]` の全文に従う。
未読なら次のコマンドで読み込む。Claude Code では `codex` を `claude` に置き換える。

```sh
python3 "$HOME/dotfiles/agent/hooks/required-skills.py" bundle --client codex |
  python3 -c 'import json, sys; print(json.load(sys.stdin)["text"])'
```

相対パスは上記の `path` にある公式スキルを基準にする。読み込めなければ原因を伝える。
依頼があればそのまま進める。名前だけなら適用したことを短く返す。
