---
name: qwen-ui
description: MacBook や Ubuntu から Windows の Qwen に画像とルールを渡し、単一 HTML の UI 案を受け取って確認する。利用者が qwen-ui を名指しするか、Windows の Qwen で UI を作るようはっきり頼んだときだけ使う。通常の UI 実装には使わない。
---

# Qwen UI

依頼元（MacBook / Ubuntu）の `~/LocalLLM/orca-ui.py` が、ペアリング済みの Orca を使って Windows の Qwen に依頼し、画像ごとの HTML を受け取る。

## 守る範囲

- 利用者が指定した画像とルールだけを送る。素材が指定されていなければ尋ねる。
- 素材と生成 HTML は Windows にも残る。秘密情報や個人情報が写った素材は送らない。
- HTML を公開せず、既存プロジェクトへ組み込まない。必要なら別の依頼として受ける。
- 接続リンク、トークン、鍵をコマンドの記録、ファイル、報告に書かない。`orca environment list` が出す接続先の URL も報告に写さない。

## 1. 接続確認

Ubuntu の普通のシェルでは、以下の `orca` を `orca-ide` に置き換える。

```sh
orca environment list --json
orca status --environment Windows --json
orca worktree ps --environment Windows --json
orca terminal list --environment Windows --worktree name:LocalLLM --json
python3 ~/LocalLLM/orca-ui.py --help
```

- `Windows` が登録済みで `reachable`、`LocalLLM` が一覧にあれば進む。
- `terminal list` に生成中の端末があれば、新しい依頼を出さない（Windows 側のポートは1つ）。
- `orca-ui.py` がない、未ペアリング、Windows に届かない場合は止めて報告する。初回の接続は `~/LocalLLM/ORCA-UI.md` を参照する。

## 2. 素材

- ルールは UTF-8 のファイル1つ。
- 画像は PNG か JPEG を1枚以上、1枚10MB まで。画像とルールを base64 にした合計は約 30MB まで。

ルールの例（架空データ）:

```markdown
# 画面ルール（架空データ）
- 単一のHTMLで作る。外部リソースは使わない。
- 画像の表と文言をそのまま再現する。
- 検索欄は id="search"。入力のたびに表の行を部分一致で絞り込む。
- 「リセット」ボタンは id="reset"。検索欄を空にして全行を表示する。
- 一致が0件なら「該当なし」を表示する。
- 画面幅390pxでも横スクロールが出ないようにする。
```

## 3. 依頼

出力は、実行した場所に新しくできる `qwen-ui-*/` に入る。素材のあるフォルダか、専用の作業フォルダで実行する。
起動に最大45秒、生成の待ちに最大10分かかるため、バックグラウンド実行にするか、時間切れを12分以上にする。

```sh
python3 ~/LocalLLM/orca-ui.py Windows rules.md stock.png tasks.png \
  --note '一致0件のときも表の行を削除したりinnerHTMLを書き換えたりしない。「該当なし」は表の外の要素を表示・非表示で切り替える。'
```

この `--note` は、検索とリセットがある表で、0件のあとのリセットが失敗した実例への対策。検索がない画面では、必要な指示に置き換えるか省く。

成功すると、最初に `Orca term_...`、最後に画像ごとの HTML の絶対パスが出る。端末のハンドルは控える。

## 4. 返送照合

Windows 側の `ui-output` と受信ファイルの SHA-256 を比べる。Windows 側のファイル名は `01-screen1.html` の形で、番号は画像を指定した順になる。
`--command` の中の `$` が手元のシェルで展開されないよう、単一引用符で囲む。

```sh
orca terminal create --environment Windows --worktree name:LocalLLM --shell pwsh.exe --title 'Qwen UI hash' \
  --command 'Get-ChildItem ui-output -Recurse -Filter *.html | Sort-Object LastWriteTime | Select-Object -Last 6 | ForEach-Object { (Get-FileHash $_.FullName).Hash.ToLower() + [char]32 + $_.Directory.Name + [char]47 + $_.Name }' --json
orca terminal read --environment Windows --terminal <返されたhandle> --limit 100 --json
orca terminal close --environment Windows --terminal <返されたhandle> --json

shasum -a 256 qwen-ui-*/*.html   # Ubuntu は sha256sum
```

端末の読み取りは数秒待ってから行う。`ui-output` のフォルダ名は依頼元に出ないので、新しい順に見て、全ファイルのハッシュが1つのフォルダ内で一致するものを今回の出力とする（同じ入力では過去の出力と同じ内容になりうる）。一致するフォルダがなければ成功と報告しない。

## 5. 中断や失敗のあと

依頼元の処理が止まっても、Windows 側の生成は続いて端末が残ることがある。再実行する前に、同じ依頼が動いていないか、完了していないかを確かめる。

1. `orca terminal list --environment Windows --worktree name:LocalLLM --json` で端末を調べ、控えたハンドルや `Qwen UI` が残っていれば `terminal read --limit 1000` で状態を見る。
2. `QWEN_UI_DONE` があれば完了しているので再実行しない。それもエラーもなければ生成中とみなし、待つ。
3. 4章の方法で `ui-output` を調べる。中断した依頼の HTML があれば生成し直さず、その場所を利用者に伝える。
4. 端末も出力もない場合に限り、1回だけ再実行する。同じ失敗が続くならエラー文を報告して止める。

自分の依頼だと分かる端末だけを閉じる。受信に失敗して長い HTML が疑われる場合も、繰り返し実行しない（読み取りは最大1000行）。

## 6. 確認

生成結果は毎回、実画面で確かめる。撮り方は [ui-screenshot](../ui-screenshot/SKILL.md) に従う。

- ネットワークを切った状態のブラウザで HTML を開き、外部への読み込みと JavaScript エラーがないこと。
- 検索がある画面は、次の順に操作する: 一致する語で絞り込む → リセット → 存在しない語で0件（「該当なし」）→ リセットで全行が戻る。
- 幅 390px（高さ 844px）と依頼の画面幅（指定がなければ元画像の幅）で撮り、横スクロール、文字の折り返し、重なりを見る。
- 元画像と並べ、幅、余白、色の違いを書き出す。同じ見た目とは限らない。

問題が見つかったら内容を報告する。`--note` を直した再生成は、利用者の依頼の範囲で行う。

## 報告

保存先の絶対パス、ハッシュ照合の結果、操作と幅ごとの確認結果、元画像との差、未確認の点を伝える。
