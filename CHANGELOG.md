# Changelog

All notable changes to `zshef` are documented in this file.

## [v1.0.0](https://github.com/yasuhiroki/zshef/releases/tag/v1.0.0) (2026-12-14)

### Features
- Unify macOS naming to `macos` (`zshef::<cmd>::macos{,::before,::after}`, `zshef::util::os::is_macos`, `zshef::util::os::macos::*`, `ZSHEF_MACOS_INSTALL_CMD`) with backward-compatible aliases (`::osx`, `is_osx`, `zshef::util::os::mac::*`, `ZSHEF_MAC_INSTALL_CMD`)
- Execute lifecycle hooks in layer order (common then OS-specific): `before` -> `<os>::before` -> main -> `<os>` -> `after` -> `<os>::after`
- Continue on cookbook errors by default and print a consolidated failure summary (`[<phase>] <file>`) on stderr; support `--fail-fast` / `--stop-on-error`, `--continue-on-error`, and `ZSHEF_FAIL_FAST`
- Recursively traverse cookbook subdirectories in depth-first pre-order (e.g. `cookbooks/asdf.zshef` -> `cookbooks/asdf/nodejs.zshef` -> `cookbooks/asdf/nodejs/textlint.zshef`)
- Add Debian helpers: `zshef::util::os::debian::add_repo` (signed APT repo setup supporting `.gpg`/`.asc`, `--arch`, `--no-update`), `zshef::util::os::debian::is_installed`, `ZSHEF_DEBIAN_USE_SUDO`, and `ZSHEF_DEBIAN_APT_OPTS`
- Add macOS package check helper `zshef::util::os::macos::is_installed` (also available as `zshef::util::os::mac::is_installed`)

### Bug Fixes
- Propagate cookbook `source` and lifecycle hook errors cleanly, and quote working directory paths and arguments across `interface.sh` and `bin/zshef`
- Match cookbook targets accurately by exact path/segment, normalize `.zshef`/`cookbooks/` target inputs, deduplicate overlapping targets, and fail on missing targets
- Gate debug logs behind `ZSHEF_DEBUG` / `ZSHEF_LOG_LEVEL=debug`, send error logs to stderr, and disable ANSI colors on non-TTY or when `NO_COLOR` / `ZSHEF_NO_COLOR` is set
- Check zsh `$functions` table in `zshef::util::mng::is_defined`, avoid shell exit on empty arguments in `is_installed`, and dynamically unset `zshef::<cmd>::*` hooks
- Detect Debian via `/etc/debian_version` and `/etc/os-release` (`ID`/`ID_LIKE`), forward all package arguments in `os::install` / `os::update`, and return non-zero on unsupported OSes
- Exact-match outdated Homebrew formulas in `macos::update` (`brew outdated --quiet`) and forward multiple package arguments in `macos::install` / `macos::update`
- Fix `ZSHEF_DEBIAN_INSTALL_CMD` lookup in `debian.sh`, fix `command not found 'is'` bug, and quote/forward all package arguments in `go::install` / `go::update`
- Make `install.sh` POSIX `sh`-compatible and idempotent (`git pull --ff-only` on existing clones), and deduplicate `PATH` via zsh array lookup in `init.sh`

### CI, Tests & Documentation
- Run all `test/*_test.sh` files in isolated zsh processes, expand cross-platform test coverage, and migrate CI from CircleCI to GitHub Actions (Ubuntu + macOS matrix)
- Add `.gitignore`, `CHANGELOG.md`, and update `README.md` with lifecycle hooks, recursive cookbooks, helpers, and environment variables

**Full Changelog**: https://github.com/yasuhiroki/zshef/compare/v0.0.6...v1.0.0

## [v0.0.6](https://github.com/yasuhiroki/zshef/releases/tag/v0.0.6) (2021-09-27)

- use `go install` instead of `go get`

## [v0.0.5](https://github.com/yasuhiroki/zshef/releases/tag/v0.0.5) (2019-12-31)

- Support subdirectory
  - For example, `cookbooks/ruby/rubocop.zshef` runs by `zshef run ruby` command

## [v0.0.4](https://github.com/yasuhiroki/zshef/releases/tag/v0.0.4) (2018-08-06)

- Implement zshef init command
- Add before/after function

## [v0.0.3](https://github.com/yasuhiroki/zshef/releases/tag/v0.0.3) (2017-08-15)

- Fix bug, `brew outdated` command stdout has not space when passing through a pipe

## [v0.0.2](https://github.com/yasuhiroki/zshef/releases/tag/v0.0.2) (2017-06-04)

- Add functions for mac install/update script

## [v0.0.1](https://github.com/yasuhiroki/zshef/releases/tag/v0.0.1) (2017-05-20)

- [x] Implement `zshef install` command
- [x] Implement `zshef update` command
- [x] Implement `zshef run` command
