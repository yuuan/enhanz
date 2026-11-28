# enhanz 実装メモ

使い方・設定変数・各引数の動作は [README.ja.md](../README.ja.md) を参照。ここには README に書いていない実装の詳細だけを置く。

## `enhanz::cd` の判定順序

上から順に判定し、最初に当てはまったもので動作が決まる。

1. 引数が 2 つ以上（`cd old new` など）→ `builtin cd "$@"`
2. 引数なし、標準入力がパイプ、`enhanz::cd::ready::stdin` が成功 → 標準入力の各行を候補にして選ぶ
3. `enhanz::cd::mode` で引数が `ENHANZ_ARG_*` のどれに当たるかを決める（`REPLY` に `hyphen` / `single_dot` / `double_dot` / `home` / 空）
4. どれにも当たらず、引数が `-` 以外の `-` で始まる文字列か `+N` → `builtin cd "$@"`（`-P` / `-L` / `--` / `-N` など）
5. `enhanz::cd::ready` が失敗（非対話・端末でない・フィルタがない）→ 素の `cd`。3 で当たった引数は本来の意味（`-` / `.` / `..` / `$HOME`）に読み替える
6. 3 の結果で分岐する
   - `hyphen`: `ENHANZ_HYPHEN_MODE` に従う（`dirstack` / `zi` / `builtin`、それ以外は警告して `dirstack`）
   - `single_dot` / `double_dot` / `home`: 候補を列挙して選ぶ
   - 当たらない: 引数なしなら zoxide の候補から選ぶ。`-`（`ENHANZ_ARG_HYPHEN` を変えた場合）か存在するディレクトリなら `builtin cd`。次に `builtin cd "$1"` を試し（`CDPATH` で見つかる場合）、失敗したら `zi "$1"`

zoxide を使う 3 か所（引数なし、`zi "$1"`、`ENHANZ_HYPHEN_MODE=zi`）は、`enhanz::has` で `zoxide` / `zi` が見つからなければそれぞれ `builtin cd`、`builtin cd "$1"`、`builtin cd -` にする。

`enhanz::cd::ready` の条件は `[[ -o interactive ]] && [[ -t 0 && -t 1 ]] && enhanz::filter::available`。`enhanz::cd::ready::stdin` は `-t 0` の代わりに `-p /dev/stdin` を見る（fzf は `/dev/tty` からキー入力を読むため）。

選択の結果が空（キャンセル）なら終了ステータス 0 で何もしない。`enhanz::filter` が失敗した（候補 0 件で `no entry`）場合だけ 1 を返す。

## 候補の形式

| 列挙関数 | 並び | 除外 | 末尾の `/` |
|----------|------|------|-----------|
| `enhanz::list::zoxide` | 先頭に `$HOME`、続けて zoxide の frecency 順 | カレントディレクトリ（`zoxide query --list --exclude "$PWD"`） | なし |
| `enhanz::list::dirstack` | `$dirstack` の順（新しい順） | カレントディレクトリと重複（`local -aU`） | なし |
| `enhanz::list::subdirs` | 指定パス自身、続けて `fd --type d --max-depth "$ENHANZ_FD_MAX_DEPTH"` の結果（`fd` がなければ `fdfind`、どちらもなければ `find -mindepth 1 -maxdepth N`） | `ENHANZ_EXCLUDE` に従う。fd には `--hidden --no-ignore-vcs` を付けておき、`dot` / `gitignore` があればそれぞれ外し、`git` があれば `--exclude .git` を足す。`find` では `dot` / `git` を `\( -name '.*' -o -name .git \) -prune` にし、`gitignore` は無視 | あり（fd に合わせる。`find` の結果には付け足す。`/` は `//` にしない） |
| `enhanz::list::parents` | 直上の親から `/` まで | なし（`/` では何も出さない） | あり |

`enhanz::list::subdirs` は指定パスを `${base:A}` で絶対パスにしてから使う。`enhanz::list::parents` は論理的な `$PWD` をそのまま使う（シンボリックリンクを解決しない）。

## フィルタの実行

`enhanz::filter` は候補を標準入力から読み、件数で分岐する。

- 0 件: `no entry` を標準エラーに出して 1
- 1 件: フィルタを起動せずにそのまま出力
- 2 件以上: `ENHANZ_USE_ABBREV=true` なら `enhanz::abbrev` で `$HOME` を `~` にしてから、`enhanz::filter::command` で作ったコマンドを `eval` する。選ばれた行が `~` / `~/…` なら `$HOME` に戻して出力。選択が空なら何も出さずに 0

### `{preview}` の置き換え

`enhanz::filter::command` は、`ENHANZ_FILTER` に `{preview}` があれば `enhanz::preview::command` の結果を `${(qq)…}` でクォートして置き換え、`REPLY` に入れる。`{preview}` がなければ `ENHANZ_FILTER` をそのまま使う。

`enhanz::preview::command` は `ENHANZ_PREVIEW` を返す。`ENHANZ_USE_ABBREV=true` のときは、fzf が `{}` を `'~/src'` のように引用符付きで渡して `~` が展開されないため、次の形に包む。fzf はプレビューを `$SHELL` で実行するので POSIX sh の書き方にしている。

```sh
p={}; case "$p" in "~"|"~/"*) p="$HOME${p#\~}";; esac; <ENHANZ_PREVIEW の {} を "$p" に置き換えたもの>
```

`ENHANZ_PREVIEW` の既定値（eza / GNU・busybox の ls / BSD の ls）だけは `init.sh` の読み込み時に決める。それ以外の設定変数はすべて実行時に読む。

## 内部関数

利用者の zsh オプション（`KSH_ARRAYS` など）で動作が変わらないよう、補助の関数は先頭で `emulate -L zsh` する。`enhanz::cd` だけは `builtin cd` が利用者の `AUTO_PUSHD` や `CHASE_LINKS` などを使えるように `emulate` せず、`setopt local_options no_ksh_arrays no_sh_glob` で必要なオプションだけを戻す。

メイン

- `enhanz::cd` - メイン関数
- `enhanz::cd::mode` - 引数が `ENHANZ_ARG_*` のどれに一致するかを `REPLY` に設定
- `enhanz::cd::ready` - 対話的に動作できるか判定
- `enhanz::cd::ready::stdin` - パイプで渡された候補を対話的に選べるか判定
- `enhanz::has` - コマンド（関数を含む）が使えるか判定

フィルタ

- `enhanz::filter` - 候補の件数に応じてフィルタを実行し、選ばれた行を出力
- `enhanz::filter::command` - `{preview}` を置き換えた、実行するフィルタを `REPLY` に設定
- `enhanz::filter::available` - `ENHANZ_FILTER` の先頭のコマンドが存在するか判定
- `enhanz::preview::command` - `{preview}` に入るプレビューコマンドを `REPLY` に設定
- `enhanz::abbrev` - パスの先頭の `$HOME` を `~` に置き換える（パスの区切りでのみ。`$HOME2` は対象外）

候補の列挙

- `enhanz::list::zoxide`
- `enhanz::list::dirstack`
- `enhanz::list::subdirs`
- `enhanz::list::parents`

## テストの構成

- `spec/spec_helper.sh` - zoxide の初期化と `init.sh` の読み込み
- `spec/enhanz_spec.sh` - テスト本体。ShellSpec は非対話で動くため、対話的な動作は `enhanz::cd::ready`（と `enhanz::cd::ready::stdin`）を常に成功するスタブにして確かめる。端末が必要なもの（実際の判定、`$(...)` でのフォールバック、パイプ、`AUTO_PUSHD`）は `script` で疑似端末を用意し、`zsh -fic` で確かめる
- `Taskfile.yml` の `build` は、ソースのチェックサムに加えてイメージがあるかも `status` で見る（チェックサムだけだと、イメージを消したときにビルドが飛ばされるため）
