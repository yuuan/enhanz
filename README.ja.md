<div align="center">

enhan/z
===

[English](README.md) | **日本語**

enhanz は [zoxide](https://github.com/ajeetdsouza/zoxide) と [fzf](https://github.com/junegunn/fzf) を使った ***zsh 用の拡張 `cd`*** です。[enhancd](https://github.com/babarot/enhancd) にインスパイアされて作りました。

</div>

いつもどおり `cd` と打つだけです。行き先を選ぶ場面になると、enhanz がファジーファインダーを開きます。よく行くディレクトリ、上の階層のディレクトリ、さっきまでいたディレクトリ、パイプで渡したパスの中から、行き先を選べます。

この体験は私が考えたものではありません。[@babarot](https://github.com/babarot) さんの [enhancd](https://github.com/babarot/enhancd) が長年提供してきたものです。私は enhancd をリリース当初から愛用してきました。いつもの `cd` と変わらない感覚で、行きたいディレクトリを迷わず選べるその操作性に、深い敬意を抱いています。enhanz は、その手触りをできるだけそのままに、移動の記録を zoxide の frecency データベースに任せた実験的なツールです。気に入っていただけたら、まずは enhancd にスターを付けてください。

<!-- vim-markdown-toc GFM -->

* [はじめに](#はじめに)
* [使い方](#使い方)
  * [引数なし](#引数なし)
  * [ハイフン (`-`)](#ハイフン--)
  * [ダブルドット (`..`)](#ダブルドット-)
  * [シングルドット (`.`)](#シングルドット-)
  * [ホーム (`~`)](#ホーム-)
  * [パイプ](#パイプ)
  * [対話的な端末の外では](#対話的な端末の外では)
* [インストール](#インストール)
  * [手動](#手動)
  * [プラグインマネージャーを使う](#プラグインマネージャーを使う)
* [設定](#設定)
* [enhanz と enhancd](#enhanz-と-enhancd)
  * [enhancd からの移行](#enhancd-からの移行)
* [既知の問題](#既知の問題)
* [開発](#開発)
* [謝辞](#謝辞)
* [ライセンス](#ライセンス)

<!-- vim-markdown-toc -->

## はじめに

zsh、[zoxide](https://github.com/ajeetdsouza/zoxide)、[fzf](https://github.com/junegunn/fzf)、[fd](https://github.com/sharkdp/fd) が必要です。Debian や Ubuntu で入る `fdfind` という名前の fd も使えます。どちらもなければ `find` を使います。[eza](https://github.com/eza-community/eza) は任意で、入っていればプレビューが見やすくなります。

今のシェルで試すには、次のように実行します。

```zsh
eval "$(zoxide init zsh)"   # enhanz は zoxide のデータベースと `zi` を使います
source ./init.sh
alias cd='enhanz::cd'
```

これで `cd` はいつもどおりに使えて、以下で説明する対話的な機能も使えるようになります。

既定のフィルタは、ディレクトリのプレビュー付きの `fzf-tmux` です。tmux を使っていない場合や、fzf のパッケージに `fzf-tmux` が含まれていない場合は、読み込んだ後に普通の `fzf` に切り替えてください。既定のプレビューはそのまま使えます。

```zsh
ENHANZ_FILTER="${ENHANZ_FILTER/#fzf-tmux/fzf}"
```

## 使い方

enhanz の `cd` の使い方は、組み込みの `cd` とほとんど同じです。

```console
$ cd [-|..|.|~] [<dir>]
```

引数 | 動作
---|---
(なし) | zoxide が記録しているディレクトリを一覧にする。先頭には常に `$HOME` を出す
(なし) + パイプ | 標準入力の各行を一覧にする (例: `ghq list -p \| cd`)
`-` | ディレクトリスタックを新しい順に一覧にする。スタックが空なら `cd -` と同じ
`..` | 今いるディレクトリの親をすべて一覧にする
`.` | 今いるディレクトリ自身とそのサブディレクトリを一覧にする
`~` | `$HOME` 自身とそのサブディレクトリを一覧にする
`<dir>` (存在する。`CDPATH` 上も含む) | 組み込みの `cd` と同じく、`dir` へ直接移動する
`<dir>` (見つからない) | zoxide の `zi <dir>` に渡す
`-P`、`-L`、`--`、`+N`、`-N`、`cd old new` | そのまま組み込みの `cd` に渡す

どの一覧にも、次の決まりがあります。

- 候補が 1 件だけなら、ファインダーを開かずにそこへ移動します
- 候補が 0 件なら、`no entry` と表示して終了ステータス `1` を返します
- ファインダーを閉じた (<kbd>Esc</kbd> / <kbd>Ctrl-C</kbd>) ときは、enhancd と同じく何もせずに `0` を返します

### 引数なし

`cd` だけを実行すると、zoxide が記録しているディレクトリを frecency (使った頻度と新しさ) の順に一覧にします。組み込みの `cd` なら `$HOME` へ移動するので、先頭には常に `$HOME` を出します。今いるディレクトリは、選んでも移動しないので一覧から外します。

```console
$ cd
❯ _
  4/4
> /home/you
  /home/you/src/github.com/you/project
  /home/you/.config/nvim
  /tmp
```

### ハイフン (`-`)

`cd -` は、[ディレクトリスタック](https://zsh.sourceforge.io/Doc/Release/Shell-Builtin-Commands.html#index-pushd) (`$dirstack`) を新しい順に一覧にします。今いるディレクトリと重複は除きます。さっきまでいた場所に戻るときに便利です。

```console
$ cd -
❯ _
  3/3
> /home/you/src/github.com/you/project
  /tmp
  /home/you/.config/nvim
```

スタックには `pushd` したときに積まれます。`cd` するたびに積むには、`AUTO_PUSHD` を有効にしてください。

```zsh
setopt auto_pushd pushd_ignore_dups
```

スタックが空のときは、普通に `$OLDPWD` へ戻ります。[`ENHANZ_HYPHEN_MODE`](#設定) で、`-` を常に組み込みの `cd -` と同じにしたり、`zi` に渡したりもできます。

### ダブルドット (`..`)

`cd ..` は、今いるディレクトリの親を、近い順にすべて一覧にします。`cd ../../..` と打たなくても、どの階層にもすぐ戻れます。これは enhancd のダブルドットと同じ動きで、enhancd 自身は [zsh-bd](https://github.com/Tarrasch/zsh-bd) にならっています。

たとえば `~/src/github.com/you/project` にいるときは、次のようになります。

```console
$ cd ..
❯ _
  6/6
> /home/you/src/github.com/you/
  /home/you/src/github.com/
  /home/you/src/
  /home/you/
  /home/
  /
```

`cd ..` は「1 つ上へ移動する」だけにしておきたい場合は、`ENHANZ_ARG_DOUBLE_DOT=...` のように、この機能を別の引数に移せます。

### シングルドット (`.`)

組み込みの `cd .` は何もしません。enhanz では、今いるディレクトリ自身とそのサブディレクトリを `fd` で一覧にします。深さは `ENHANZ_FD_MAX_DEPTH` (既定 `1`) で変えられます。既定では、`.` で始まるディレクトリ、`.gitignore` で無視されたディレクトリ、`.git` は出しません。出すものは `ENHANZ_EXCLUDE` で変えられます。

```console
$ cd .
❯ _
  4/4
> /home/you/src/github.com/you/project/
  /home/you/src/github.com/you/project/docs/
  /home/you/src/github.com/you/project/spec/
  /home/you/src/github.com/you/project/src/
```

### ホーム (`~`)

`cd ~` (または `cd $HOME`) は、`cd .` と同じ要領で `$HOME` 自身とそのサブディレクトリを一覧にします。深さは同じ `ENHANZ_FD_MAX_DEPTH` (既定 `1`) で変えられます。`cd .` と共通の設定なので、大きくすると両方に効きます。

### パイプ

zsh 版の enhancd と同じく、パスをパイプで `cd` に渡して、その中から選べます。

```console
$ ghq list -p | cd
```

標準入力を使うのは、標準入力がパイプで、かつ引数がないときだけです。それ以外のときは、組み込みの `cd` と同じく標準入力を無視します。

### 対話的な端末の外では

enhanz がファインダーを開くのは、次の条件をすべて満たすときだけです。

- 対話シェルである
- 標準入力と標準出力が端末である (パイプで渡す場合は、標準入力の代わりに「標準入力がパイプである」)
- `ENHANZ_FILTER` のコマンドが存在する

満たさないとき (スクリプトの中、`$(...)` の中、fzf のないマシンなど) は、組み込みの `cd` とまったく同じに振る舞います。`cd` は `$HOME` へ、`cd ..` は 1 つ上へ、`cd -` は `$OLDPWD` へ移動し、存在しないディレクトリは `zi` に渡さずにエラーになります。`ENHANZ_ARG_DOUBLE_DOT=...` のように変えた引数は、本来の意味に読み替えます。

同じように、zoxide が入っていないときは、zoxide を使う操作だけが組み込みの `cd` の動作になります。引数なしの `cd` は `$HOME` へ移動し、存在しないディレクトリはエラーになり、`ENHANZ_HYPHEN_MODE=zi` は `cd -` と同じになります。

## インストール

enhanz は `init.sh` という 1 つの zsh スクリプトです。どの方法で入れる場合も、`eval "$(zoxide init zsh)"` の**後**に読み込み、エイリアスは自分で設定してください。enhancd と違い、enhanz は `cd` のエイリアスを自動では作らないので、好きな名前を付けられます。

```zsh
# .zshrc
eval "$(zoxide init zsh)"
# ... ここで enhanz を読み込む (下記参照) ...
alias cd='enhanz::cd'

# 任意: `cd -` で最近のディレクトリから選べるようにする
setopt auto_pushd pushd_ignore_dups
```

### 手動

```zsh
git clone https://github.com/yuuan/enhanz ~/.enhanz
```

```zsh
# .zshrc
source ~/.enhanz/init.sh
```

### プラグインマネージャーを使う

<details>
<summary><a href="https://github.com/zplug/zplug">zplug</a></summary>

```zsh
zplug "yuuan/enhanz", use:init.sh
```

</details>

<details>
<summary><a href="https://github.com/zdharma-continuum/zinit">zinit</a></summary>

```zsh
zinit ice pick"init.sh"
zinit light yuuan/enhanz
```

</details>

<details>
<summary><a href="https://github.com/rossmacarthur/sheldon">sheldon</a></summary>

```toml
[plugins.enhanz]
github = "yuuan/enhanz"
use = ["init.sh"]
```

</details>

<details>
<summary><a href="https://github.com/babarot/afx">afx</a></summary>

```yaml
github:
  - name: yuuan/enhanz
    description: An enhanced cd built on zoxide and fzf
    owner: yuuan
    repo: enhanz
    plugin:
      sources:
        - init.sh
```

</details>

## 設定

どの変数も `cd` のたびに読むので、`init.sh` を読み込む前でも後でも設定でき、いつ変えても効きます。

<details>
<summary><strong><code>ENHANZ_FILTER</code></strong></summary>

対話的なフィルタのコマンドです。候補を標準入力に渡して評価し、選ばれた行を受け取ります。既定値は次のとおりです。

```
fzf-tmux --preview {preview} --preview-window right,50% --height 35% --reverse --ansi
```

`{preview}` は、プレビューのコマンド ([`ENHANZ_PREVIEW`](#設定)) を表します。自分でフィルタを書くときは、プレビューのコマンドを直接書かずに `{preview}` と書いてください。細かいところは enhanz が面倒を見ます。

```zsh
ENHANZ_FILTER='fzf --preview {preview} --height 40% --reverse --ansi'
```

行を読んで選んだ行を出力するコマンドなら、fzf 以外でも使えます。先頭のコマンドが見つからないときは、組み込みの `cd` として振る舞います。

</details>

<details>
<summary><strong><code>ENHANZ_PREVIEW</code></strong></summary>

`ENHANZ_FILTER` の `{preview}` に入るプレビューのコマンドです。`{}` が候補のパスに置き換わります。設定していなければ、`init.sh` を読み込むときに、次のうち最初に当てはまるものを使います。

- eza があれば `eza -alF --tree --level 1 --group-directories-first --git-ignore --git --no-user --no-time --no-filesize --no-permissions --color=always {}`
- GNU または busybox の `ls` なら `ls -alF --color=always {}`
- それ以外 (BSD / macOS) なら `ls -alFG {}`

</details>

<details>
<summary><strong><code>ENHANZ_USE_ABBREV</code></strong></summary>

`true` にすると、enhancd の `ENHANCD_USE_ABBREV` と同じく、一覧の `$HOME` を `~` と表示します。選んだパスは `cd` の前に元に戻します。置き換えるのはパスの先頭のまとまりだけなので、`/home/you2` のようなパスはそのままです。既定値は `false` です。

`ENHANZ_FILTER` で `{preview}` を使っていれば、プレビューもそのまま表示されます。

<details>
<summary>仕組み</summary>

fzf はプレビューに候補を `'~/src'` のように引用符で囲んで渡すので、そのままではシェルが `~` を展開しません。この設定を有効にすると、enhanz は `{preview}` を、先頭の `~` を `$HOME` に戻してから `ENHANZ_PREVIEW` を実行する短い POSIX sh のスクリプトに置き換えます。fzf はプレビューを `$SHELL` で実行するので、`$SHELL` が POSIX 互換のシェルである必要があります ([既知の問題](#既知の問題) を参照)。

</details>

</details>

<details>
<summary><strong><code>ENHANZ_HYPHEN_MODE</code></strong></summary>

`cd -` の動きです。既定値は `dirstack` です。

値 | 動き
---|---
`dirstack` | ディレクトリスタックから選ぶ。空なら `cd -`
`zi` | zoxide の `zi` に渡す
`builtin` | 常に組み込みの `cd -`

それ以外の値は、警告を出して `dirstack` として扱います。

</details>

<details>
<summary><strong><code>ENHANZ_ARG_*</code></strong></summary>

それぞれの一覧を開く引数です。enhancd の `ENHANCD_ARG_*` にあたります。

変数 | 既定値 | 開く一覧
---|---|---
`ENHANZ_ARG_HYPHEN` | `-` | [ディレクトリスタック](#ハイフン--) (`ENHANZ_HYPHEN_MODE` も参照)
`ENHANZ_ARG_DOUBLE_DOT` | `..` | [親ディレクトリ](#ダブルドット-)
`ENHANZ_ARG_SINGLE_DOT` | `.` | [今いるディレクトリとそのサブディレクトリ](#シングルドット-)
`ENHANZ_ARG_HOME` | `~` | [`$HOME` とそのサブディレクトリ](#ホーム-)

変えたり、空文字列にして無効にしたりすると、元の引数は組み込みの `cd` の動きに戻ります。たとえば `ENHANZ_ARG_DOUBLE_DOT=...` にすると、`cd ...` で親を一覧にし、`cd ..` は 1 つ上へ移動するだけになります。

シェルは `cd ~` を `cd $HOME` に展開するので、`ENHANZ_ARG_HOME` は `~` を展開した形にも一致します。

</details>

<details>
<summary><strong><code>ENHANZ_FD_MAX_DEPTH</code></strong></summary>

`cd .` と `cd ~` でサブディレクトリを探す深さです。既定値は `1` です。

</details>

<details>
<summary><strong><code>ENHANZ_EXCLUDE</code></strong></summary>

`cd .` と `cd ~` の一覧から外すものです。次の値を、空白かカンマで区切って並べます。既定値は `dot gitignore git` です。

値 | 外すもの
---|---
`dot` | `.` で始まるディレクトリ
`gitignore` | `.gitignore` で無視されたディレクトリ
`git` | `.git` ディレクトリ

たとえば、`.config` などは出しつつ `.git` は隠したい場合は、次のようにします。

```zsh
export ENHANZ_EXCLUDE="gitignore git"
```

空文字列にすると、すべてを出します。fd が入っておらず `find` を使う場合は、`gitignore` は効きません。

</details>

## enhanz と enhancd

enhanz は enhancd の操作にできるだけ合わせていますが、別の、ずっと小さな道具です。複数のシェルで使いたい場合や、独自のオプションが必要な場合は enhancd を使ってください。

&nbsp; | enhancd | enhanz
---|---|---
シェル | bash、zsh、fish | zsh のみ
移動の記録 | 独自のログ (`~/.enhancd/enhancd.log`) | zoxide の frecency データベース
`cd -` | ログから最新の 10 件 | ディレクトリスタック (`pushd` / `AUTO_PUSHD`)
存在しない `cd <name>` | ログからあいまい検索 | zoxide の `zi <name>`
フィルタ | `fzy:fzf:peco:sk:zf` のうち最初に見つかったもの | 1 つのコマンド (既定は `fzf-tmux`)
独自のオプション (`config.ltsv`) | あり | なし
フィルタや端末がないとき | フィルタが見つからなければ組み込みの `cd` | 対話シェルでない、端末でない、フィルタが見つからない、のいずれかで組み込みの `cd`

### enhancd からの移行

`tools/import-enhancd.zsh` で、enhancd のログを zoxide のデータベースに取り込めます。使い始めから、これまでよく使っていたディレクトリが `cd` の一覧に出るようになります。

```zsh
zsh tools/import-enhancd.zsh --dry-run | less   # 取り込む内容を確かめる
zsh tools/import-enhancd.zsh                    # ${ENHANCD_DIR:-~/.enhancd}/enhancd.log を取り込む
```

enhancd のログには、いつ、何回移動したかは残っておらず、順序しかありません。また、enhancd が走査しただけで実際には入っていないディレクトリも含まれます。そこでこのスクリプトは、新しいものほど高く、どれも 1 以下の rank を付けます。これは 1 回の実際の移動で加わる量より小さいので、実際に移動したディレクトリはすぐに取り込んだものより上に来ます。二度と移動しなかったものは、zoxide のエイジングで消えていきます。もう存在しないディレクトリと `_ZO_EXCLUDE_DIRS` に当てはまるディレクトリは取り込みません。データベースに既にあるエントリには加算します。`--limit N` で新しい `N` 件だけを取り込めます。別のログを読むときはパスを渡してください。

## 既知の問題

- 実験的なツールのため、今後仕様が変わる可能性があります
- zsh 専用です。`init.sh` は zsh 独自の書き方を使っています
- 既定のフィルタは `fzf-tmux` です。fzf のパッケージによっては (Alpine など) 含まれておらず、その場合は `ENHANZ_FILTER` を設定するまで、何も言わずに組み込みの `cd` として振る舞います ([はじめに](#はじめに) を参照)
- ディレクトリスタックは今のシェルの中だけのものです。enhancd のログと違い、`cd -` はシェルをまたいで記録を覚えていません
- `ENHANZ_USE_ABBREV=true` のとき、プレビューには `$SHELL` が zsh や bash などの POSIX 互換のシェルである必要があります。`$SHELL` が fish のときは動きません

## 開発

テストは [ShellSpec](https://github.com/shellspec/shellspec) で書いていて、Docker コンテナ (Alpine に zsh、fzf、fd、eza、zoxide、util-linux の `script` を入れたもの) で実行します。[go-task](https://taskfile.dev) と Docker が必要です。

```sh
task test    # 必要ならイメージをビルドしてからテストを実行
task build   # イメージのビルドのみ
```

対話的な動きは `enhanz::cd::ready` をスタブにして確かめ、本物の端末が必要な部分は `script` で疑似端末を用意して確かめています。

## 謝辞

enhanz は、[@babarot](https://github.com/babarot) さんの [enhancd](https://github.com/babarot/enhancd) なしには生まれませんでした。`cd` らしさを保ったまま対話的に選べる `cd` という考え方、`..` と `.` の一覧、`cd` へのパイプ、ファインダーを閉じたらキャンセルできること、`ENHANCD_ARG_*` や `ENHANCD_USE_ABBREV` の設定。これらはすべて enhancd から学んだもので、enhanz はできる限り enhancd の動きに合わせています。素晴らしい道具をありがとうございます。

また、実際の仕事のほとんどを担っている [zoxide](https://github.com/ajeetdsouza/zoxide)、[fzf](https://github.com/junegunn/fzf)、[fd](https://github.com/sharkdp/fd)、[eza](https://github.com/eza-community/eza) にも感謝します。

## ライセンス

[MIT](LICENSE)
