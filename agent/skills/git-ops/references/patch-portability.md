# 共有checkoutを変えずに保存パッチを検査する

対象repoのルートで実施する。`base` は `git ls-remote origin refs/heads/<branch>` と照合した完全なcommit ID、`patch` は保存差分の絶対パスにする。元の作業場所が残っていれば `git diff --cached --binary | sha256sum` と `sha256sum "$patch"` を比較する。形式が違えば内容を照合し、統合版と個別版を重ねない。

## 適用可否

以下は同じ隔離用のBashセッションで行う。作業後は抜ける。実checkoutの後続操作に一時indexの環境変数を残さない。

```bash
set -euo pipefail
git cat-file -e "$base^{commit}"
d=$(mktemp -d); mkdir "$d/objects"
export GIT_ALTERNATE_OBJECT_DIRECTORIES="$(git rev-parse --path-format=absolute --git-path objects)"
export GIT_OBJECT_DIRECTORY="$d/objects" GIT_INDEX_FILE="$d/index"
git read-tree "$base"
if git apply --cached --check --verbose "$patch"; then
  git apply --cached "$patch"
else
  printf 'Inspect failing paths before continuing: %s\n' "$d"
fi
```

`--check` は変更しない。失敗したら各pathの基点間の差分を確認する。`--3way` を試す場合も一時indexのみで行い、未解決のまま続けない。以下は **bun.lockだけ** が競合し、ルートのmanifestだけで依存を解決できる場合の手順。workspaceやローカル依存があれば必要なファイルを含む隔離checkoutを使う。

## Bunのロックファイルだけを作り直す

```bash
git read-tree "$base"
git apply --cached --exclude=bun.lock "$patch"
mkdir "$d/project"
git show :package.json > "$d/project/package.json"
git show "$base:bun.lock" > "$d/project/bun.lock"
```

`packageManager` 指定のBunを使う。Linux x64で別版が必要なら、対象manifestの `overrides` をnpmが解釈しないよう、空の別prefixにツールだけを用意する。

```bash
version=$(node -p 'require(process.argv[1]).packageManager' "$d/project/package.json")
[[ $version =~ ^bun@([0-9]+\.[0-9]+\.[0-9]+)$ ]]
v=${BASH_REMATCH[1]}
mkdir "$d/tool"
(cd "$d/tool" && npm install --prefix "$PWD" --ignore-scripts --no-audit --no-fund "@oven/bun-linux-x64@$v")
b="$d/tool/node_modules/@oven/bun-linux-x64/bin/bun"
test "$("$b" --version)" = "$v"
(cd "$d/project" && "$b" install --ignore-scripts --lockfile-only && "$b" install --ignore-scripts --frozen-lockfile --dry-run)
git update-index --cacheinfo 100644,"$(git hash-object -w "$d/project/bun.lock")",bun.lock
git diff --cached "$base" -- package.json bun.lock
```

新基点で削除した依存の復活、意図しない更新、他の変更の欠落を調べる。`--dry-run` は実インストールやビルドの証拠にしない。

## 再適用検査

```bash
git diff --cached --check "$base"
git diff --cached --stat "$base"
git diff --cached --binary "$base" > "$d/preview.patch"
test -s "$d/preview.patch"
git read-tree "$base"
git apply --cached --check "$d/preview.patch"
git apply --cached "$d/preview.patch"
git diff --cached --check "$base"
git diff --cached --binary "$base" | cmp - "$d/preview.patch"
```

保存する場合は検査済みのpreviewと基点をrepo外の成果置き場へ渡す。実反映前に対象ブランチの先端を再確認し、動いていれば再検査する。実インストール、ビルド、画面検証はそれぞれ別に記録する。
