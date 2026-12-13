# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Repository purpose

Personal dotfiles repo that bootstraps a developer workstation. There is no application code here — the repo is a set of [Taskfile](https://taskfile.dev) definitions that drive `apt`, `curl`, and `git clone` to install and configure a fixed list of tools. It targets Ubuntu/Debian (uses `apt`, `dpkg`, `lsb_release`, `add-apt-repository`).

## Common commands

All commands run from the repo root via the `task` binary (must be installed first; see README).

- `task --list-all` — discover every task across all included Taskfiles.
- `task install` — run every tool's `install` (git, zsh, docker, mise, atuin) in order. This is also the default target.
- `task config` — run every tool's `config` (git, zsh, docker, mise, task, claude, ddterm). Atuin has no `config` task.
- `task <ns>:install` / `task <ns>:config` — operate on one tool only, where `<ns>` is `git`, `zsh`, `docker`, `mise`, `atuin`, `task`, `claude`, or `ddterm`.
- `task mise:tools` — install/pin the mise-managed runtimes (go, python, uv, prek, lazydocker) at the versions declared in `TaskfileMise.yaml` vars.
- `task atuin:update` — update an already-installed atuin.
- `task zsh:update` — fast-forward the powerlevel10k, zsh-syntax-highlighting and zsh-autosuggestions clones. oh-my-zsh's own updater only pulls `~/.oh-my-zsh`, so without this they stay at their clone-time commit. The `status:` check fetches and compares `HEAD` with `@{u}`, so up-to-date clones are skipped.
- `task update` — run `zsh:update` and `atuin:update`. Everything else updates itself (oh-my-zsh), comes through apt/snap, or is pinned in `mise.toml`.
- `task test` — run `tests/*.test.sh`. They exercise task logic (the `mise:tools` awk parser, the `deps:apt` status regex, the `claude:config` symlinks, the `zsh:config` edits to `~/.zshrc` against a scratch `HOME`) through `task --dry` with stub binaries on `PATH`, so nothing is installed and nothing outside the repo is touched.
- `task lint` — `prek run --all-files` over `prek.toml`: Taskfile/Renovate/workflow schema validation, actionlint, shellcheck and editorconfig-checker. Hooks must not need `task` or anything else outside prek's own environments, because CI runs them through a shared workflow that installs only prek.

Tasks are idempotent: each defines `status:` / `preconditions:` checks (e.g. `dpkg --get-selections | grep …`, `test -d …`, `mise ls --installed <tool> | grep …`) so re-running skips work that's already done. When editing or adding tasks, preserve this property — add a `status:` check that detects the post-condition rather than relying on the command itself being safe to re-run.

## Architecture

The top-level `Taskfile.yaml` is a thin aggregator. It `includes:` one Taskfile per tool and exposes only meta-targets (`install`, `config`, `update`, `lint`, `test`, `default`). All real work lives in the per-tool files:

- `TaskfileGit.yaml` — adds the `git-core/ppa`, installs git, copies `.gitattributes` to `~/`, sets global aliases (`cleanup`, `cleanup-remote`) and config (default branch `main`, bitbucket SSH rewrite for Go).
- `TaskfileZsh.yaml` — installs zsh + oh-my-zsh (unattended curl installer), then in `config` clones powerlevel10k, zsh-syntax-highlighting, and zsh-autosuggestions into `${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}`, installs the pinned UbuntuMono Nerd Font into `~/.local/share/fonts/NerdFonts/`, and switches the login shell. It edits `~/.zshrc` in place rather than owning it, because the mise, task and atuin tasks append to it too: `sed` sets the `ZSH_THEME=` and `plugins=(…)` lines, and the powerlevel10k instant prompt block (`zsh/p10k-instant-prompt.zsh`) and `source ~/.p10k.zsh` line are added as `p10k configure` would. `~/.p10k.zsh` is a symlink to `zsh/p10k.zsh`; a regular file there is replaced only when identical. The `~/.zshrc` edits run one after another, never as parallel `deps`.
- `TaskfileDdterm.yaml` — `config` sets the ddterm GNOME Shell extension's font to the Nerd Font through `gsettings --schemadir` on the extension's own schema. It is skipped when ddterm is not installed; installing ddterm is manual.
- `TaskfileDocker.yaml` — adds Docker's official apt repository (keyring under `/etc/apt/keyrings`), installs `docker-ce docker-ce-cli containerd.io docker-compose-plugin`, then in `config` creates the `docker` group and adds `$USER` to it.
- `TaskfileMise.yaml` — installs mise via `sudo snap install mise --classic` (the `clean` dep first removes any older `/usr/local/bin/mise` left by the previous `mise.run` install method). The `config` task appends `eval "$(mise activate zsh)"` to `~/.zshrc`. The `tools` task parses `[tools]` out of `mise.toml` with awk and applies every pin in one `mise use -g` call — all tools come from mise's built-in registry, so no third-party plugins or apt build-deps are required (mise installs Python from python-build-standalone by default, and lazydocker comes from the `aqua:jesseduffield/lazydocker` registry entry).
- `TaskfileTask.yaml` — configures `task` line completion in zsh by appending `eval "$(task --completion zsh)"` to `~/.zshrc`.
- `TaskfileClaude.yaml` — runs `claude-config/install.sh`, which symlinks `claude-config/CLAUDE.md` and each `claude-config/skills/<name>/` into `~/.claude` (or `$CLAUDE_CONFIG_DIR`). The script stays standalone so sandboxes without `task` can run it; it refuses to replace a file that isn't already a symlink. The `status:` compares every link's target. `claude-config/CLAUDE.md` is the user's *global* Claude Code rules, not this repo's — this file is.
- `TaskfileAtuin.yaml` — runs the upstream `setup.atuin.sh` installer; requires `~/.zshrc` to exist.
- `TaskfileDeps.yaml` — internal-only helper exposing a single `apt` task that takes a `DEP` var and idempotently installs it. Other Taskfiles include this as `deps:` (marked `internal: true`) and call `task: deps:apt` with `vars: { DEP: … }`. When adding a new apt-installable dependency, route it through this helper rather than calling `sudo apt install` directly so the `dpkg --get-selections` status check is consistent.

### Version pinning

Tool versions live in `mise.toml` at the repo root, not in the Taskfile. To bump one, edit that file — `task mise:tools` compares each pin against `mise ls --installed <tool>` and re-runs `mise use -g` for the whole set on any mismatch. `mise use -g` merges into `~/.config/mise/config.toml`, so tools pinned there outside this repo survive the run.

Two consequences of that layout:

- `mise.toml` is a *reference* copy, not a symlink or a mirror of the global config. The global config may legitimately hold more than this file does.
- An unpinned entry (`<tool> = "latest"`; none today) can't be compared against a resolved version, so the `status:` check skips it; it is only refreshed when some other pin changes.

Renovate's built-in `mise` manager parses `mise.toml` with no custom-manager config, which is why the pins live in that format. Only the first version listed per tool is updated, so don't add fallback versions. Renovate is meant to run through the Mend Renovate GitHub App, so there is no Renovate workflow file. Besides `mise.toml` it also bumps the action versions in `.github/workflows/` and the hook `rev`s in `prek.toml`. Renovate has no prek manager and its `pre-commit` manager only reads `.pre-commit-config.yaml`, so `prek.toml` is covered by a regex custom manager that expects each `rev =` line directly under its `repo =` line. Dependabot is not used: it has no ecosystem for `mise.toml`. The Taskfiles pin only downloads, as a var under a `# renovate: datasource=… depName=…` comment (the Nerd Fonts release in `TaskfileZsh.yaml`), which a second regex custom manager picks up. Everything else comes from apt, snap, curl-piped installers and default-branch `git clone`s.

### CI

- `.github/workflows/pre-commit.yml` — runs `prek.toml` through `fizyk/actions-reuse`'s `shared-pre-commit.yml` (pinned by SHA), the same workflow as the author's other packages.
- `.github/workflows/ci.yml` — `task test` on every push to `main` and every PR.
- `.github/workflows/e2e.yml` — on PRs, weekly, and on demand: runs `task install`, `task config` and `task mise:tools` on a fresh `ubuntu-24.04` runner, smoke-tests the result, then re-runs the tasks that have `status:` checks and fails if any of them printed a `task: [name] …` line (that is, ran a command again). A task you add with a `status:` belongs in that re-run list.

### Conventions

- Task's key is `run: once`, not `runs:`. Task silently ignores unknown keys; the `check-taskfile` hook catches them.
- Quote `test -f` paths with `$HOME`, not `~`: a quoted tilde isn't expanded.
- `.editorconfig` enforces 4-space indent and LF endings for `*.sh` only; YAML files are not covered.
- `.gitattributes` sets language-aware `diff=` drivers for `.go`, `.py`, `.md`, `.sh`. The git `config` task copies this file to `~/.gitattributes` and points global `core.attributesfile` at it, so the same diff drivers apply outside this repo.
