# Zshef

# Description

Zshef is a tool for management your dotfiles, install scripts and others.  
Briefly, Zshef is alike Chef.  But Zshef does not need ruby.

# Installation

## CLI

```sh
$ curl -fsSL https://raw.githubusercontent.com/yasuhiroki/zshef/master/install.sh | sh
```

Then add the following line to your `~/.zshrc`:

```sh
source "${HOME}/.zshef/init.sh"
```

Re-running `install.sh` updates an existing clone via `git pull --ff-only`.

## Zplug

```sh
zplug "yasuhiroki/zshef", use:init.sh
```

## Manual

```sh
$ export ZSHEF_HOME=/path/to/.zshef
$ git clone https://github.com/yasuhiroki/zshef $ZSHEF_HOME
$ source $ZSHEF_HOME/init.sh
```

## Required

- zsh: version 5.0+

# Feature

- Management your dotfiles.
- Management your bin file.
- Management your install/update/config scripts across macOS and Debian/Ubuntu.

# Usage

## CLI

```sh
$ zshef init
```

```sh
$ zshef run [targets...]
```

```sh
$ zshef install [targets...]
```

```sh
$ zshef update [targets...]
```

```sh
$ zshef config [targets...]
```

```sh
$ zshef [options] <command> [options] [targets...]
```

Available options:
- `--fail-fast`, `--stop-on-error`: Stop immediately on the first cookbook error.
- `--continue-on-error`: Continue running remaining cookbooks and phases on error (default).
- `-h`, `--help`: Show help message.

By default, when a cookbook fails, `zshef` continues running remaining cookbooks and subsequent phases (`install`, `update`, `config` in `zshef run`), then exits with status `1` after printing a failure summary showing the failed phase and `.zshef` file:

```text
[10:27:23][ZSHEF][ERROR] Failed cookbooks (2):
[10:27:23][ZSHEF][ERROR]   [install] ./cookbooks/git.zshef
[10:27:23][ZSHEF][ERROR]   [config] ./cookbooks/vim.zshef
```

## Zshef file (`cookbooks`)

zshef runs `*.zshef` files in the `cookbooks` directory.

### Recursive Subdirectories and Target Selection

When no targets are given, zshef runs top-level `cookbooks/*.zshef` files and recursively descends into matching subdirectories in depth-first pre-order:

```text
cookbooks/
├── asdf.zshef
└── asdf/
    ├── nodejs.zshef
    └── nodejs/
        └── textlint.zshef
```

Running `zshef install` executes `asdf.zshef` -> `asdf/nodejs.zshef` -> `asdf/nodejs/textlint.zshef`.  
A subdirectory is traversed only when its parent `.zshef` file exists (orphan subdirectories without a parent `.zshef` are skipped unless targeted directly).

Targets can be passed by cookbook name, relative path, or `.zshef` path (e.g., `git`, `git.zshef`, `asdf/nodejs`, `textlint`, `./cookbooks/asdf/nodejs.zshef`). Overlapping targets are deduplicated while preserving argument order, and missing targets fail with a non-zero exit status.

### Lifecycle Hooks

For each command (`install`, `update`, `config`), zshef invokes defined functions in the following order (`<os>` is `macos` on macOS or `debian` on Debian/Ubuntu; `osx` is also supported as a backward-compatible alias):

1. `zshef::<cmd>::before`
2. `zshef::<cmd>::<os>::before`
3. `zshef::<cmd>`
4. `zshef::<cmd>::<os>`
5. `zshef::<cmd>::after`
6. `zshef::<cmd>::<os>::after`

```sh
function zshef::install() {
  :
}

function zshef::install::macos() {
  :
}

function zshef::install::debian() {
  :
}

function zshef::update() {
  :
}

function zshef::config() {
  :
}
```

### Example

sample for git install/update zshef file

```sh
#!/usr/bin/env zsh

function zshef::install() {
  :
}

function zshef::install::macos() {
  zshef::util::mng::is_installed "git" || {
    zshef::util::os::macos::install "git"
  }
}

function zshef::install::debian() {
  zshef::util::os::debian::is_installed "git" || {
    zshef::util::os::debian::install "git"
  }
}

function zshef::update() {
  :
}

function zshef::update::macos() {
  zshef::util::mng::is_installed "git" && {
    zshef::util::os::macos::update "git"
  }
}

function zshef::config() {
  git config --global push.default simple
}
```

### Example Usage

```sh
$ ls
cookbooks

$ ls ./cookbooks
git.zshef

$ zshef run
[10:27:21][ZSHEF] install start
[10:27:21][ZSHEF] Run ./cookbooks/git.zshef
[10:27:21][ZSHEF] install end
[10:27:21][ZSHEF] update start
[10:27:21][ZSHEF] Run ./cookbooks/git.zshef
git is already updated
[10:27:23][ZSHEF] update end
[10:27:23][ZSHEF] config start
[10:27:23][ZSHEF] Run ./cookbooks/git.zshef
[10:27:23][ZSHEF] config end
```

# Utility Helpers

- **OS (`zshef::util::os::*`)**:
  - `is_macos` (alias: `is_osx`), `is_linux`, `is_debian`
  - `install <pkg...>`, `update <pkg...>`
- **macOS (`zshef::util::os::macos::*`, alias: `zshef::util::os::mac::*`)**:
  - `install <pkg...>`, `update <pkg...>`, `is_installed <pkg>`
- **Debian (`zshef::util::os::debian::*`)**:
  - `install <pkg...>`, `update <pkg...>`, `is_installed <pkg>`
  - `add_repo [--arch <arch>] [--no-update] <name> <keyring_url> <repo_url> [suite] [components...]`
- **Go (`zshef::util::lang::go::*`)**:
  - `install <pkg...>`, `update <pkg...>`
- **Management (`zshef::util::mng::*`)**:
  - `is_installed <cmd>`, `is_defined <fn>`, `unset <cmd>`
- **Logging (`zshef::util::log::*`)**:
  - `echo`, `echos`, `header`, `headers`, `debug`, `debugs`, `error`, `errors`

# Environment Variables

| Variable | Description | Default |
| --- | --- | --- |
| `ZSHEF_HOME` | Install directory used by `install.sh` | `${HOME}/.zshef` |
| `ZSHEF_REPO_URL` | Git repository URL used by `install.sh` | `https://github.com/yasuhiroki/zshef.git` |
| `ZSHEF_FAIL_FAST` | Stop on first cookbook error (`1`, `true`, `yes`) | `0` |
| `ZSHEF_DEBUG` | Enable debug logs (`1`, `true`, `yes`) | unset |
| `ZSHEF_LOG_LEVEL` | Set to `debug` to enable debug logs | unset |
| `NO_COLOR` / `ZSHEF_NO_COLOR` | Disable ANSI color output | unset |
| `ZSHEF_MACOS_INSTALL_CMD` | Package manager command for macOS (fallback: `ZSHEF_MAC_INSTALL_CMD`) | `brew` |
| `ZSHEF_DEBIAN_INSTALL_CMD` | Package manager command for Debian | `apt` |
| `ZSHEF_DEBIAN_USE_SUDO` | Privilege escalator for Debian (`false`/`0`/`""` to disable) | `sudo` |
| `ZSHEF_DEBIAN_APT_OPTS` | Extra flags passed to `apt install`/`upgrade` (e.g. `-y`) | unset |
| `ZSHEF_GO_INSTALL_CMD` | Command used by `go::install` and `go::update` | `go install` |

# Development

## Test

```sh
$ zsh test.sh
```

# Author

@yasuhiroki

# License

[MIT](./LICENSE)
