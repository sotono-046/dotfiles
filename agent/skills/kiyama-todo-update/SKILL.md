---
name: kiyama-todo-update
description: kiyama-backoffice の doc/todo にある進捗の管理HTML（index.html、業務ワークフロー地図、進み具合の棚卸し、画面の棚卸し）を最新の網羅表・git・書類で作り直す。利用者が「管理HTMLを更新して」「doc/todo を最新にして」のように、この管理HTMLの更新をはっきり頼んだときだけ使う。ほかの作業のついでや、頼まれていないときには使わない。
---

# kiyama doc/todo 管理HTMLの更新

木山産業向けバックオフィスの進み具合を、`<repo>/doc/todo/` の HTML に反映し直す。`<repo>` は kiyama-backoffice の checkout。更新を頼まれたときだけ行い、頼まれていないファイルや画面は変えない。

## 始める前

1. `<repo>/doc/todo/木山産業_管理.md` を読む。決定事項、未決事項、作り直し方、更新履歴がある。
2. 作業する checkout で `git fetch origin dev main` を実行する。スクリプトは網羅表と画面のファイルを `origin/dev` と `origin/main` から読む。共有 checkout の HEAD は動かさない。commit まで頼まれているときは、AGENTS.md のとおり `scripts/new-agent-worktree.sh` で作った worktree で作業する。
3. 前回の数字を控えておく。`index.html` の「進み具合」の欄の値を、更新後と比べるために使う。

## 機械で作り直すもの

`doc/todo` を作業フォルダにして、次の順に実行する。`<repo>` は fetch 済みの checkout の絶対パス。

```bash
python3 -I _build/refresh_repo_steps.py <repo> _build/repo_steps.json   # 網羅表の写し（112手順の状態）
python3 -I _build/build_status.py _build 業務ワークフロー地図.html 進み具合の棚卸し.html
python3 -I _build/build_screens.py <repo> _build 画面の棚卸し.html
python3 -I _build/build_index.py _build index.html
```

各スクリプトが出す件数（できる・一部・まだ、画面数、手順がそろった画面数、main と同じ版の画面数）を、前回の数字と比べる。増減があれば、どの手順や画面が変わったかを網羅表の差分で確かめてから報告する。

## 書類から手で直すもの

次の値は網羅表にないので、スクリプトは作り直さない。新しい打合せ資料・進捗表・契約書・議事録を読んで、変わった所だけ直す。書類にない数字は入れない。

- `_build/progress.json` の `as_of`（時点の日付）と、木山産業が受け入れを確かめた業務の数と注記。
- `_build/diagrams.py` の `CONTRACT_ROUNDS`（契約の回ごとの各項目の状態）と、`contract_rounds()` の今日の線（`today = X(...)` の数は 10/1 からの日数）。
- `_build/build_status.py` の `MOVES`（10/8 以降の動き）、`GROUPS` と `GROUP_IDS`（止まっている理由と、それに入る手順）、`CONTRACT_DEFERRED`（契約上の扱い）、業務ごとの状態の文。
- `業務ワークフロー地図.html` の本文と図。この HTML はスクリプトで作り直せないので、直接直す。`_build/restyle.py` は最初に一度だけ使ったもので、もう一度流すと図が重複する。

手で直したら、上の「機械で作り直すもの」をもう一度流して、index と各資料の数字をそろえる。

## 守ること

- Drive の資料は読むだけにする。資格情報（請求システムの ID・PW、ログイン一覧）、名簿、Access の本体は開かない。
- 個人のメールアドレスや資格情報を HTML に書かない。お客さまの担当者名は、リポジトリの content にすでに出ている範囲にとどめる。
- 「できる」（網羅表が本システムで行えるとした手順）と、木山産業が本番で受け入れたことを混ぜない。受け入れを書類で確かめられないときは 0 のまま残す。
- 見た目はライトモードだけ、Astryx Neutral のテーマ（`_build/astryx-neutral.css` と `_build/page.css`）のままにする。PDF とタスクボードは作らない（2026-11-10 に利用者が取り下げた）。

## 確かめること

- 4つの HTML を、パソコンの幅とスマホの幅（390px）でスクリーンショットに撮って目で見る。UI を確かめるときは `ui-screenshot` スキルに従う。スマホの幅で横にはみ出さないことも確かめる。
- 各 HTML の中の `.html` へのリンク先がすべてあることを確かめる。
- `木山産業_管理.md` の更新履歴に、日付、何を見て何を直したか、主な数字の変化を1行で足す。

## 終わったら

更新した資料、数字の変化（前回と今回）、手で直した所とその出典、確かめたこと、確かめられなかったことを報告する。commit・push・PR は頼まれたときだけ行い、`git-ops` スキルと AGENTS.md に従って `dev` に向けて出す。
