<div align="center">

enhan/z
===

**English** | [日本語](README.ja.md)

enhanz is ***an enhanced `cd` for zsh***, built on [zoxide](https://github.com/ajeetdsouza/zoxide) and [fzf](https://github.com/junegunn/fzf), and inspired by [enhancd](https://github.com/babarot/enhancd).

</div>

Typing `cd` feels the same as always, but whenever there is a choice to make, enhanz opens a fuzzy finder so you can pick where to go: from the directories you visit often, from the directories above the current one, from the directories you just left, or from anything you pipe in.

That experience is not my invention. It is the one [enhancd](https://github.com/babarot/enhancd) by [@babarot](https://github.com/babarot) has offered for years. I have relied on enhancd since its early days, and I have deep respect for how it lets you choose where to go without ever feeling different from the `cd` you already know. enhanz is an experimental tool that keeps that feel while letting zoxide's frecency database remember where you have been. If you like what you see here, please go and star enhancd first.

<!-- vim-markdown-toc GFM -->

* [Getting Started](#getting-started)
* [Usage](#usage)
  * [No argument](#no-argument)
  * [Hyphen (`-`)](#hyphen--)
  * [Double-dot (`..`)](#double-dot-)
  * [Single-dot (`.`)](#single-dot-)
  * [Home (`~`)](#home-)
  * [Piping](#piping)
  * [Outside an interactive terminal](#outside-an-interactive-terminal)
* [Installation](#installation)
  * [Manual](#manual)
  * [Using a plugin manager](#using-a-plugin-manager)
* [Configuration](#configuration)
* [enhanz and enhancd](#enhanz-and-enhancd)
  * [Migrating from enhancd](#migrating-from-enhancd)
* [Known issues](#known-issues)
* [Development](#development)
* [Acknowledgements](#acknowledgements)
* [License](#license)

<!-- vim-markdown-toc -->

## Getting Started

enhanz needs zsh, [zoxide](https://github.com/ajeetdsouza/zoxide), [fzf](https://github.com/junegunn/fzf) and [fd](https://github.com/sharkdp/fd). `fdfind`, the name fd is installed under on Debian and Ubuntu, works too, and without either one enhanz falls back to `find`. [eza](https://github.com/eza-community/eza) is optional and is used for a nicer preview when installed.

To try it in your current shell:

```zsh
eval "$(zoxide init zsh)"   # enhanz uses zoxide's database and `zi`
source ./init.sh
alias cd='enhanz::cd'
```

Now `cd` works as usual, with the interactive features described below.

The default filter is `fzf-tmux` with a directory preview. If you do not use tmux, or your fzf package does not ship `fzf-tmux`, switch to plain `fzf` after sourcing. This keeps the default preview:

```zsh
ENHANZ_FILTER="${ENHANZ_FILTER/#fzf-tmux/fzf}"
```

## Usage

The usage of `cd` powered by enhanz is almost the same as the builtin `cd`.

```console
$ cd [-|..|.|~] [<dir>]
```

Argument | Behavior
---|---
(none) | List the directories zoxide remembers, with `$HOME` always at the top
(none) with a pipe | List the lines from standard input (e.g. `ghq list -p \| cd`)
`-` | List the directory stack, most recent first. Falls back to `cd -` when the stack is empty
`..` | List all parent directories of the current directory
`.` | List the current directory and its subdirectories
`~` | List `$HOME` and its subdirectories
`<dir>` (exists, also via `CDPATH`) | Go to `dir` directly, like the builtin `cd`
`<dir>` (not found) | Hand it over to zoxide's `zi <dir>`
`-P`, `-L`, `--`, `+N`, `-N`, `cd old new` | Passed to the builtin `cd` as is

A few rules apply to every list:

- When there is only one candidate, enhanz goes there without opening the finder.
- When there is none, it prints `no entry` and returns `1`.
- Cancelling the finder (<kbd>Esc</kbd> / <kbd>Ctrl-C</kbd>) does nothing and returns `0`, just like enhancd.

### No argument

`cd` alone lists what zoxide remembers, ranked by frecency. `$HOME` is always shown at the top, as the builtin `cd` would take you there. The current directory is left out, since choosing it would go nowhere.

```console
$ cd
❯ _
  4/4
> /home/you
  /home/you/src/github.com/you/project
  /home/you/.config/nvim
  /tmp
```

### Hyphen (`-`)

`cd -` lists the [directory stack](https://zsh.sourceforge.io/Doc/Release/Shell-Builtin-Commands.html#index-pushd) (`$dirstack`), most recent first, without the current directory and duplicates. It is the quickest way to go back to where you just were.

```console
$ cd -
❯ _
  3/3
> /home/you/src/github.com/you/project
  /tmp
  /home/you/.config/nvim
```

The stack is filled by `pushd`. To record every `cd`, turn on `AUTO_PUSHD`:

```zsh
setopt auto_pushd pushd_ignore_dups
```

When the stack is empty, `cd -` simply goes back to `$OLDPWD`. You can also make `-` always behave like the builtin `cd -`, or hand it over to `zi`, with [`ENHANZ_HYPHEN_MODE`](#configuration).

### Double-dot (`..`)

`cd ..` lists all parent directories of the current directory, nearest first, so you can jump back to any of them instead of typing `cd ../../..`. This works like enhancd's double-dot, which itself follows [zsh-bd](https://github.com/Tarrasch/zsh-bd).

Let's say you're in `~/src/github.com/you/project`:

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

If you'd rather keep `cd ..` as a plain "go up one level", move this feature to another argument such as `...` with `ENHANZ_ARG_DOUBLE_DOT=...`.

### Single-dot (`.`)

The builtin `cd .` does nothing. With enhanz, it lists the current directory itself and its subdirectories, using `fd`. The depth is controlled by `ENHANZ_FD_MAX_DEPTH` (default `1`). By default, directories starting with `.`, those ignored by `.gitignore` and `.git` are left out. Change this with `ENHANZ_EXCLUDE`.

```console
$ cd .
❯ _
  4/4
> /home/you/src/github.com/you/project/
  /home/you/src/github.com/you/project/docs/
  /home/you/src/github.com/you/project/spec/
  /home/you/src/github.com/you/project/src/
```

### Home (`~`)

`cd ~` (or `cd $HOME`) lists `$HOME` itself and its subdirectories, the same way as `cd .`. The depth is controlled by the same `ENHANZ_FD_MAX_DEPTH` (default `1`), so raising it affects both `cd .` and `cd ~`.

### Piping

Like enhancd on zsh, you can pipe directory paths into `cd` and choose one of them:

```console
$ ghq list -p | cd
```

Standard input is used only when it is a pipe and no argument is given. Otherwise it is ignored, as the builtin `cd` does.

### Outside an interactive terminal

enhanz opens the finder only when all of the following are true:

- the shell is interactive,
- standard input and output are terminals (for piping, standard input is a pipe instead), and
- the filter command in `ENHANZ_FILTER` exists.

Otherwise, for example in a script, inside `$(...)`, or on a machine without fzf, `cd` behaves exactly like the builtin `cd`. `cd` goes to `$HOME`, `cd ..` goes up one level, `cd -` goes back to `$OLDPWD`, and a missing directory is an error instead of a call to `zi`. Custom arguments such as `ENHANZ_ARG_DOUBLE_DOT=...` are read as their plain meaning.

Likewise, when zoxide is not installed, what needs it falls back to the builtin `cd`: `cd` with no arguments goes to `$HOME`, a missing directory is an error, and `ENHANZ_HYPHEN_MODE=zi` acts as `cd -`.

## Installation

enhanz is a single zsh script, `init.sh`. However you install it, load it **after** `eval "$(zoxide init zsh)"`, and add the alias yourself. Unlike enhancd, enhanz does not create the `cd` alias for you, so you can pick any name you like.

```zsh
# .zshrc
eval "$(zoxide init zsh)"
# ... load enhanz here (see below) ...
alias cd='enhanz::cd'

# optional: let `cd -` choose from recently visited directories
setopt auto_pushd pushd_ignore_dups
```

### Manual

```zsh
git clone https://github.com/yuuan/enhanz ~/.enhanz
```

```zsh
# .zshrc
source ~/.enhanz/init.sh
```

### Using a plugin manager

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

## Configuration

All variables are read every time you `cd`, so you can set them before or after sourcing `init.sh` and change them at any time.

<details>
<summary><strong><code>ENHANZ_FILTER</code></strong></summary>

The interactive filter command, evaluated with the candidates on standard input. It should print the selected line. Defaults to:

```
fzf-tmux --preview {preview} --preview-window right,50% --height 35% --reverse --ansi
```

`{preview}` stands for the preview command, [`ENHANZ_PREVIEW`](#configuration). When you write your own filter, just use `{preview}` instead of writing the preview command yourself, and enhanz takes care of the rest:

```zsh
ENHANZ_FILTER='fzf --preview {preview} --height 40% --reverse --ansi'
```

Any command that reads lines and prints the chosen one works, not only fzf. If its first word is not found, enhanz behaves as the builtin `cd`.

</details>

<details>
<summary><strong><code>ENHANZ_PREVIEW</code></strong></summary>

The preview command that replaces `{preview}` in `ENHANZ_FILTER`, where `{}` is the candidate path. When it is not set, `init.sh` chooses the first one that applies:

- `eza -alF --tree --level 1 --group-directories-first --git-ignore --git --no-user --no-time --no-filesize --no-permissions --color=always {}` if eza is installed
- `ls -alF --color=always {}` for GNU or busybox `ls`
- `ls -alFG {}` otherwise (BSD / macOS)

</details>

<details>
<summary><strong><code>ENHANZ_USE_ABBREV</code></strong></summary>

Set to `true` to show `$HOME` as `~` in the list, like enhancd's `ENHANCD_USE_ABBREV`. The selected path is expanded back before `cd`. Only a whole leading path component is replaced, so `/home/you2` stays as it is. Defaults to `false`.

The preview keeps working as long as your `ENHANZ_FILTER` uses `{preview}`.

<details>
<summary>How it works</summary>

fzf passes the candidate to the preview single-quoted, like `'~/src'`, so the shell would not expand `~` there. When this setting is on, enhanz replaces `{preview}` with a small POSIX sh snippet that turns a leading `~` back into `$HOME` and then runs `ENHANZ_PREVIEW` with that path. Because fzf runs the preview with `$SHELL`, this needs a POSIX-compatible `$SHELL` (see [Known issues](#known-issues)).

</details>

</details>

<details>
<summary><strong><code>ENHANZ_HYPHEN_MODE</code></strong></summary>

What `cd -` does. Defaults to `dirstack`.

Value | Behavior
---|---
`dirstack` | Choose from the directory stack, or `cd -` if it is empty
`zi` | Hand it over to zoxide's `zi`
`builtin` | Always the builtin `cd -`

An unknown value prints a warning and is treated as `dirstack`.

</details>

<details>
<summary><strong><code>ENHANZ_ARG_*</code></strong></summary>

The arguments that open each list, like enhancd's `ENHANCD_ARG_*`.

Variable | Default | Opens
---|---|---
`ENHANZ_ARG_HYPHEN` | `-` | the [directory stack](#hyphen--) (see `ENHANZ_HYPHEN_MODE`)
`ENHANZ_ARG_DOUBLE_DOT` | `..` | the [parent directories](#double-dot-)
`ENHANZ_ARG_SINGLE_DOT` | `.` | the [current directory and its subdirectories](#single-dot-)
`ENHANZ_ARG_HOME` | `~` | [`$HOME` and its subdirectories](#home-)

When you change one of them, or set it to an empty string to turn the list off, the original argument behaves as the builtin `cd` again. For example, with `ENHANZ_ARG_DOUBLE_DOT=...`, `cd ...` lists the parents and `cd ..` just goes up one level.

`ENHANZ_ARG_HOME` also matches its `~`-expanded form, since the shell expands `cd ~` to `cd $HOME`.

</details>

<details>
<summary><strong><code>ENHANZ_FD_MAX_DEPTH</code></strong></summary>

How deep `cd .` and `cd ~` look for subdirectories. Defaults to `1`.

</details>

<details>
<summary><strong><code>ENHANZ_EXCLUDE</code></strong></summary>

What `cd .` and `cd ~` leave out of the list. List any of the following, separated by spaces or commas. Defaults to `dot gitignore git`.

Value | Leaves out
---|---
`dot` | Directories starting with `.`
`gitignore` | Directories ignored by `.gitignore`
`git` | `.git` directories

For example, to list `.config` and the like but still hide `.git`:

```zsh
export ENHANZ_EXCLUDE="gitignore git"
```

Set it to an empty string to list everything. When enhanz falls back to `find` because fd is not installed, `gitignore` has no effect.

</details>

## enhanz and enhancd

enhanz follows enhancd's interface closely, but it is a different, much smaller tool. If you need cross-shell support or custom options, enhancd is the one to use.

&nbsp; | enhancd | enhanz
---|---|---
Shells | bash, zsh, fish | zsh only
Visited directories | its own log (`~/.enhancd/enhancd.log`) | zoxide's frecency database
`cd -` | the latest 10 directories from the log | the directory stack (`pushd` / `AUTO_PUSHD`)
`cd <name>` that does not exist | fuzzy search in the log | zoxide's `zi <name>`
Filter | the first available of `fzy:fzf:peco:sk:zf` | a single command (`fzf-tmux` by default)
Custom options (`config.ltsv`) | yes | no
Without a filter or a terminal | builtin `cd` when no filter is found | builtin `cd` when not interactive, not on a terminal, or no filter is found

### Migrating from enhancd

`tools/import-enhancd.zsh` copies enhancd's log into zoxide's database, so that `cd` lists the directories you have been using from the start.

```zsh
zsh tools/import-enhancd.zsh --dry-run | less   # see what will be imported
zsh tools/import-enhancd.zsh                    # import ${ENHANCD_DIR:-~/.enhancd}/enhancd.log
```

enhancd's log records neither how often nor when you visited a directory, only an order, and it also holds directories that enhancd scanned but you never entered. So the script gives each directory a rank of at most 1, higher for newer ones, which is less than a single real visit adds. Your own visits soon rank above the imported ones, and zoxide's aging removes those you never visit again. Directories that no longer exist, and those matching `_ZO_EXCLUDE_DIRS`, are skipped; entries already in the database are merged. Pass `--limit N` to import only the newest `N` directories, or a path to read another log.

## Known issues

- enhanz is experimental, and its behavior and settings may still change.
- zsh only. `init.sh` uses zsh-specific syntax.
- The default filter is `fzf-tmux`. Some fzf packages (e.g. Alpine's) do not include it, in which case enhanz quietly behaves as the builtin `cd` until you set `ENHANZ_FILTER` (see [Getting Started](#getting-started)).
- The directory stack lives in the current shell only. `cd -` does not remember directories across shells, unlike enhancd's log.
- With `ENHANZ_USE_ABBREV=true`, the preview needs `$SHELL` to be a POSIX-compatible shell such as zsh or bash. It does not work when `$SHELL` is fish.

## Development

The specs are written with [ShellSpec](https://github.com/shellspec/shellspec) and run in a Docker container (Alpine with zsh, fzf, fd, eza, zoxide and `script` from util-linux). [go-task](https://taskfile.dev) and Docker are required.

```sh
task test    # build the image if needed, then run the specs
task build   # build the image only
```

Interactive behavior is tested by stubbing `enhanz::cd::ready`, and the parts that need a real terminal run in a pseudo terminal through `script`.

## Acknowledgements

enhanz would not exist without [enhancd](https://github.com/babarot/enhancd) by [@babarot](https://github.com/babarot). The idea of an interactive `cd` that still feels like `cd`, the `..` and `.` lists, piping into `cd`, closing the finder to cancel, the `ENHANCD_ARG_*` and `ENHANCD_USE_ABBREV` settings: all of these come from enhancd, and enhanz deliberately follows its behavior wherever it can. Thank you for such a well-crafted tool.

Thanks also to [zoxide](https://github.com/ajeetdsouza/zoxide), [fzf](https://github.com/junegunn/fzf), [fd](https://github.com/sharkdp/fd) and [eza](https://github.com/eza-community/eza), which do all the heavy lifting.

## License

[MIT](LICENSE)
