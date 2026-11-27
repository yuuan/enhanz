# enhanz - zoxide + fzf による cd 拡張

## 概要

enhancd の代替として、zoxide の frecency データベースと fzf のインタラクティブ選択を組み合わせた `cd` 関数を提供する。

## 依存ツール

| ツール | 用途 |
|--------|------|
| zsh | 実行環境（`init.sh` は zsh 専用） |
| zoxide | frecency ベースのディレクトリ DB・cd フック |
| fzf / fzf-tmux | インタラクティブ選択。既定の `ENHANZ_FILTER` は `fzf-tmux` を使うため、ない環境では `ENHANZ_FILTER` を `fzf ...` に変える（見つからなければ素の `cd` として振る舞う） |
| eza (任意) | fzf プレビューでのディレクトリ表示。なければ `ls` で代替 |
| fd | サブディレクトリ列挙 |

## 設定変数

どの変数も `cd` のたびに読むので、`init.sh` の読み込み前後どちらで設定してもよく、いつ変えてもよい（`ENHANZ_PREVIEW` の既定値だけは読み込み時に決める）。

| 変数 | デフォルト | 説明 |
|------|-----------|------|
| `ENHANZ_PREVIEW` | eza / ls (後述) | `ENHANZ_FILTER` の `{preview}` に入るプレビューコマンド (`{}` が候補のパス) |
| `ENHANZ_FILTER` | fzf-tmux + `ENHANZ_PREVIEW` (後述) | fzf コマンド全体。標準入力から候補を読み、選んだ行を標準出力に出すコマンドなら fzf 以外でもよい |
| `ENHANZ_FD_MAX_DEPTH` | `1` | サブディレクトリ列挙の深さ |
| `ENHANZ_USE_ABBREV` | `false` | `true` で候補の `$HOME` を `~` と表示する（選択後は `$HOME` に戻す）。`{preview}` のプレビューも `~` に対応させる |
| `ENHANZ_ARG_HYPHEN` | `-` | 直前のディレクトリへ戻るための引数（動作は `ENHANZ_HYPHEN_MODE` で選ぶ） |
| `ENHANZ_HYPHEN_MODE` | `dirstack` | `ENHANZ_ARG_HYPHEN` の動作。`dirstack`: ディレクトリスタックから選ぶ（空なら `builtin cd -`）、`zi`: `zi` に委譲する、`builtin`: 常に `builtin cd -`。それ以外の値は警告を出して `dirstack` として扱う |
| `ENHANZ_ARG_SINGLE_DOT` | `.` | カレントディレクトリ以下を選ぶ引数 |
| `ENHANZ_ARG_DOUBLE_DOT` | `..` | 祖先を選ぶ引数 |
| `ENHANZ_ARG_HOME` | `~` | ホーム以下を選ぶ引数 (`~` を `$HOME` に展開した形にも一致) |

### ENHANZ_PREVIEW デフォルト値

`init.sh` の読み込み時に、利用できるコマンドを見て決める。

| 条件 | 値 |
|------|----|
| eza がある | `eza -alF --tree --level 1 --group-directories-first --git-ignore --git --no-user --no-time --no-filesize --no-permissions --color=always {}` |
| eza がなく、ls が `--color` 対応 (GNU / busybox) | `ls -alF --color=always {}` |
| それ以外 (BSD / macOS) | `ls -alFG {}` |

### ENHANZ_FILTER デフォルト値

```
fzf-tmux --preview {preview} --preview-window right,50% --height 35% --reverse --ansi
```

`{preview}` は、フィルタを実行するたびに（`enhanz::filter::command`）、`ENHANZ_PREVIEW` を 1 つの引数としてクォートしたものに置き換える。自分で設定した `ENHANZ_FILTER` でも同じ。`{preview}` を含まない `ENHANZ_FILTER` はそのまま使う。

`ENHANZ_USE_ABBREV=true` の場合、fzf は `{}` を `'~/src'` のように引用符で囲んで渡すため `~` が展開されない。そこで置き換えの際に、プレビューの前に先頭の `~` を `$HOME` に戻す処理（POSIX sh 互換。fzf は `$SHELL` でプレビューを実行する）を付け、`{}` を `"$p"` に置き換えたものを渡す（`enhanz::preview::command`）。

## 引数ディスパッチ

`-` / `.` / `..` / `~` は既定値で、`ENHANZ_ARG_*` で別の文字列に変えられる（enhancd の `ENHANCD_ARG_*` と同じ）。変えた場合や空文字列にした場合、元の `-` / `.` / `..` / `~` は素の `cd` として振る舞う。

例: `ENHANZ_ARG_DOUBLE_DOT=...` にすると `cd ...` で祖先を選び、`cd ..` は普通に親へ移動する。

| 入力 | 動作 |
|------|------|
| (なし) | zoxide リスト（先頭に `$HOME`、カレントディレクトリは除外）→ fzf → cd |
| (なし) + 標準入力がパイプ | 標準入力の各行を候補にする → fzf → cd（例: `ghq list -p \| cd`） |
| `-` | `ENHANZ_HYPHEN_MODE=dirstack`（既定）: ディレクトリスタック（新しい順、カレントと重複を除く）→ fzf → cd。スタックが空なら `builtin cd -`（`$OLDPWD` へ戻る）<br>`ENHANZ_HYPHEN_MODE=zi`: `zi` に委譲<br>`ENHANZ_HYPHEN_MODE=builtin`: 常に `builtin cd -`（`$OLDPWD` へ戻る） |
| `.` | カレントディレクトリ自身（先頭）+ そのサブディレクトリ → fzf → cd |
| `..` | カレントディレクトリの祖先（直上の親が先頭、`/` まで）→ fzf → cd（enhancd / zsh-bd 方式） |
| `~` / `$HOME` | ホームディレクトリ自身（先頭）+ そのサブディレクトリ → fzf → cd |
| `-P` / `-L` / `--` などのオプション、`+N` / `-N`、引数 2 つ以上 | `builtin cd` にそのまま渡す |
| 存在するディレクトリ | `builtin cd` で直接移動 |
| その他 | `zi` にそのまま渡す |

## 非対話時のフォールバック

次の条件をすべて満たすときだけ上記の対話的な動作をする。1 つでも満たさなければ、引数をそのまま `builtin cd` に渡す（素の `cd` として振る舞う）。

- 対話シェルである (`[[ -o interactive ]]`)
- 標準入力と標準出力が端末である (`-t 0 && -t 1`)。`$(cd ..; pwd)` のように出力をキャプチャしている場合は満たさない
- `ENHANZ_FILTER` の先頭のコマンドが存在する

フォールバック時は、`ENHANZ_ARG_*` に一致する引数を本来の意味（`-` / `.` / `..` / `$HOME`）に読み替える。また、引数なしで `$HOME`、`-` で `$OLDPWD`、`..` で親ディレクトリへ移動し、存在しないパスは `zi` に渡さず `cd` のエラーで終了ステータス 1 になる。

パイプで候補を渡す場合は、標準入力の代わりに「標準入力がパイプである」を条件とする（fzf は `/dev/tty` からキー入力を読む）。条件を満たさなければ標準入力は無視し、素の `cd` と同じく `$HOME` へ移動する。引数がある場合も標準入力は無視する。

## エラーハンドリング

- fzf キャンセル (Escape / Ctrl-C): サイレント no-op（移動せず、終了ステータス 0。enhancd と同じ）
- fzf 選択結果が空: 同上
- 候補が 0 件: stderr に `no entry` を出力し、fzf を起動せず終了ステータス 1（例: `/` で `cd ..`）
- 候補が 1 件: fzf を起動せず、その候補へ直接移動する
- `builtin cd` 失敗: cd のエラーメッセージがそのまま表示される

## 使用方法

```zsh
# .zshrc で zoxide init の後に source
eval "$(zoxide init zsh)"
source /path/to/enhanz/init.sh

# エイリアス設定例
alias cd='enhanz::cd'

# cd - で最近のディレクトリから選べるようにする（任意）
setopt auto_pushd pushd_ignore_dups
```

## 内部関数

メイン

- `enhanz::cd` - メイン関数
- `enhanz::cd::mode` - 引数が `ENHANZ_ARG_*` のどれに一致するかを `REPLY` に設定
- `enhanz::cd::ready` - 対話的に動作できるか判定（「非対話時のフォールバック」参照）
- `enhanz::cd::ready::stdin` - パイプで渡された候補を対話的に選べるか判定

フィルタ

- `enhanz::filter` - 候補が 2 件以上のとき `ENHANZ_FILTER` を評価して fzf を実行（0 件 / 1 件 / 空選択の扱いは「エラーハンドリング」を参照）
- `enhanz::filter::command` - `ENHANZ_FILTER` の `{preview}` を置き換えた、実行するフィルタを `REPLY` に設定
- `enhanz::preview::command` - `{preview}` に入るプレビューコマンド（`ENHANZ_USE_ABBREV` の `~` 展開を含む）を `REPLY` に設定
- `enhanz::filter::available` - `ENHANZ_FILTER` の先頭のコマンドが存在するか判定
- `enhanz::abbrev` - パスの先頭の `$HOME` を `~` に置き換える（パスの区切りでのみ。`$HOME2` は対象外）

候補の列挙

- `enhanz::list::zoxide` - zoxide リスト（カレントディレクトリを除く）の先頭に `$HOME` を追加
- `enhanz::list::dirstack` - `$dirstack` を新しい順に列挙（カレントディレクトリと重複を除く）
- `enhanz::list::subdirs` - 指定パス自身を先頭に出力し、続けて fd でサブディレクトリを列挙
- `enhanz::list::parents` - カレントディレクトリの祖先を近い順に列挙（末尾 `/` 付き、`/` では何も出力しない）

## テスト

ShellSpec のテストを Docker コンテナ（alpine + zsh / fzf / fd / eza / zoxide / util-linux の `script`）で実行する。go-task と Docker が必要。

```sh
task test    # イメージをビルドしてテストを実行
task build   # イメージのビルドのみ（Dockerfile / init.sh / spec などが変わったとき、またはイメージがないとき）
```

- `spec/enhanz_spec.sh` - テスト本体。対話的な動作は `enhanz::cd::ready` をスタブにして確かめ、端末が必要なものは `script` で疑似端末を用意して確かめる
- `spec/spec_helper.sh` - zoxide の初期化と `init.sh` の読み込み
