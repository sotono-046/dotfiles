---
name: rex-team
description: Rexでチームを組む、Herdrのように人事とPMを置く、タブで作業を分担する、Workboardの進捗を確認・再開する依頼に使う。RexでのHelix、P-A〜P-F、M-#にも対応。単独の端末操作は公式rex、Herdrを明示した操作はherdrを使う。
---

# Rexでチームを運用する

Codexでは `$rex-team start [仕事]`、Claude CodeとPiでは `/rex-team [仕事]` で開始する。「Rexで人事とPMを置いて」も同じ。Herdrの起動やプラグインは不要。

- 状況確認だけなら全コマンドを `rex --autostart=false` で始める。該当するボードとペインを読むだけで、作成・送信・更新はしない。設計相談でも起動しない。
- 再開時は既存の担当とカードを照合し、未完の作業から続ける。仕事のない初回は相談用の人事・PMと空のボードまで用意する。
- 人事・実行役として呼ばれたら指定の役割だけを担う。startを繰り返さない。

## 接続と再開

公式 `rex` スキルとインストール済みCLIのhelpを使う。対象ホスト上で実行する。別ホストへの転送や権限変更は行わない。

1. `rex whoami --json` と `rex ls --json` で接続と対象を確認。現在の会話がRex内で、起動時の情報と `REX_BLOCK` が一致するなら、`rex session inspect "$REX_BLOCK" --json` で所属を確認し、この会話をPMにする。表示中のペインから自分を推測しない。
2. Rex外でもこの会話を外部PMにできる。対象repoの既存ボードを先に探す。新規開始なら専用セッションを作る。既存の対象が複数なら対象を尋ねる。接続不能なら分担案と依頼文まで準備し、未起動と伝える。
3. 保存先は `$HOME/.local/state/rex-team/<host_id>/<session_id>/`。実IDを使い、`umask 077` で作成。PMだけが `board.md` を更新する。repoの絶対パス、目標、PMのblock ID、外部PMなら会話IDまたは引き継ぎ記録、人事とボードのID、各カードを保存。別repoのボードを流用しない。既存PMが稼働中ならPMを増やさず、そこへ依頼を引き継ぐ。担当を特定できなければ更新を保留する。
4. `rex block ls -s "$sid" --json` と記録を照合。新規操作の直前に役割と対象を再確認し、操作ごとに返った完全なIDを記録する。応答が途切れたら一覧と出力を照合してから不足分だけ補う。送信済みか不明なら再送しない。

## 相談とボードの準備

以下は必要な行だけ実行する。sidはsession_id、pmはPMのblock ID、repoとboardは絶対パス。担当のCLIは指定を優先し、指定がなければ利用可能なCodexを使う。起動前に実行ファイルと初期プロンプトの渡し方をhelpで確認する。

人事への初期指示には「rex-teamの人事として担当の選定、配置と交代だけを行い、作業指示はPMに任せる。役割を復唱して待機」と対象repo、権限、連絡先を含める。

```sh
# Rex内では既存PMの右に人事を置く
rex split -s "$sid" -b "$pm" --split=right --label HR --focus=false -c "$repo" --json -- codex "$hr_prompt"

# 外部PMで新規開始するときだけ、人事を最初のペインにする
rex new "$project" --window HR -c "$repo" --json -- codex "$hr_prompt"

# 外部PMで再開し、既存セッションに人事だけが欠けている場合
rex window new -s "$sid" HR --focus=false -c "$repo" --json -- codex "$hr_prompt"

# board.md 作成後、別タブで表示する。更新後は R で再読込
rex window new -s "$sid" Workboard --focus=false -c "$repo" --json -- less -S "$board"
```

newの返り値は `.session_id` と `.initial_windows[0].block_ids[0]`、splitとwindow newでは `.block_ids[0]` を使う。新しいセッションは自動で表示されないので名前とIDを伝える。人事の返答を確認してから分担する。

## 作業の分担

人間は人事にもPMにも相談できる。複数案件では共通の人事と案件別PMを置き、ボードごとに書き手を一人にする。Helix等の指定時は[編成表](../herdr/references/pipelines.md)の担当と順序だけを参照し、端末操作は本手順に従う。

1. PMは依頼をカードに分け、人事に必要な能力と作業場所を伝える。人事は既存担当を確認し、足りない担当だけを作る。外部PMへの返答は人事ペインに出す。
2. 人事は1カードにつき1ペインを割り当てる。例は `rex window new -s "$sid" "$card" --focus=false -c "$repo" --json -- codex "$role_prompt"`。初期指示には役割、PM、対象と待機指示を入れる。人事はIDと役割の確認結果をPMに返す。
3. PMだけが依存条件を満たした作業を配信する。同じファイルやGit indexの書き手は一人に限る。必要なら独立したcheckoutを使い、レビューは実装者と分ける。元の許可範囲を全員に引き継ぎ、外部送信・commit・push・deployを追加しない。
4. 依頼文にはカードIDと版、目的、対象と除外範囲、許可した変更、完了条件、検証方法、報告先を含める。担当は成果の場所、検証結果、残課題を自分のペインに報告する。人間の直接指示を優先し、PMと共有する。

## 送信と回収

`bid` は対象の完全なblock ID。自分や無関係な端末には送らない。毎回一覧と画面から送信先の役割、対話中のCLI、入力待ちを確認する。シェル・承認画面・作業中・不明な状態では送信しない。

```sh
rex block inspect -s "$sid" "$bid" --json
rex capture -s "$sid" -b "$bid" --trim
# 確認後、制御文字や改行のない一行の依頼を送る
printf '%s' "$message" | rex send -s "$sid" -b "$bid"
# 入力欄と宛先を再確認してから確定する
rex send-key -s "$sid" -b "$bid" enter
```

Activity Modeまたは時間を区切った `rex events -s "$sid" --json` で変化を追い、captureで質問と結果を回収する。状態通知がなければ対象を再読する。rex waitはプロセス終了用。無応答、終了、done表示だけで採用しない。交代時は旧担当の停止を確認し、回収できた成果と未回収分、残作業を記録して版を上げる。既存ペインを勝手に閉じない。

ボードの各行は次の形式にする。長い依頼・結果は同じ保存先のカード別ファイルに分け、秘密や端末履歴を転記しない。

```text
状態 | ID/版 | 依頼と理由 | 担当・block ID | 依存 | 完了条件 | 成果・検証 | 確認待ち
```

PMは受領後にtodoからdoing、提出後にreviewへ進め、成果物と検証結果が条件を満たしたらdoneにする。差し戻しは理由を記録してdoingへ戻す。保留時は理由と再開条件を残す。最後に相談先、ボードの場所、採用した成果、未確認事項を報告する。
