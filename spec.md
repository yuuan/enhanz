# enhanz - zoxide + fzf による cd 拡張

## 概要

enhancd の代替として、zoxide の frecency データベースと fzf のインタラクティブ選択を組み合わせた `cd` 関数を提供する。

## 依存ツール

| ツール | 用途 |
|--------|------|
| zoxide | frecency ベースのディレクトリ DB・cd フック |
| fzf / fzf-tmux | インタラクティブ選択 |
| eza | fzf プレビューでのディレクトリ表示 |
| fd | サブディレクトリ列挙 |

## 設定変数

| 変数 | デフォルト | 説明 |
|------|-----------|------|
| `ENHANZ_FILTER` | fzf-tmux + eza プレビュー (後述) | fzf コマンド全体 |
| `ENHANZ_FD_MAX_DEPTH` | `1` | サブディレクトリ列挙の深さ |

### ENHANZ_FILTER デフォルト値

```
fzf-tmux --preview 'eza -alF --tree --level 1 --group-directories-first --git-ignore --git --no-user --no-time --no-filesize --no-permissions --color=always {}' --preview-window right,50% --height 35% --reverse --ansi
```

## 引数ディスパッチ

| 入力 | 動作 |
|------|------|
| (なし) | zoxide リスト（先頭に `$HOME`）→ fzf → cd |
| `-` | `zi` に委譲（zoxide インタラクティブ） |
| `.` | カレントディレクトリ自身（先頭）+ そのサブディレクトリ → fzf → cd |
| `..` | 親ディレクトリ自身（先頭）+ そのサブディレクトリ → fzf → cd |
| `~` / `$HOME` | ホームディレクトリ自身（先頭）+ そのサブディレクトリ → fzf → cd |
| 存在するディレクトリ | `builtin cd` で直接移動 |
| その他 | `zi` にそのまま渡す |

## エラーハンドリング

- fzf キャンセル (Escape / Ctrl-C): サイレント no-op（何もしない）
- fzf 選択結果が空: 何もしない
- `builtin cd` 失敗: cd のエラーメッセージがそのまま表示される

## 使用方法

```zsh
# .zshrc で zoxide init の後に source
eval "$(zoxide init zsh)"
source /path/to/enhanz/init.sh

# エイリアス設定例
alias cd='enhanz::cd'
```

## 内部関数

- `enhanz::filter` - `ENHANZ_FILTER` を評価して fzf を実行
- `enhanz::list::subdirs` - 指定パス自身を先頭に出力し、続けて fd でサブディレクトリを列挙
- `enhanz::list::zoxide` - zoxide リストの先頭に `$HOME` を追加
- `enhanz::cd` - メイン関数
