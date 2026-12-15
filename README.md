# dotfiles

Shell, Git, editor and terminal configuration for one person, in the
[Holman topical layout](https://github.com/holman/dotfiles): every directory
is a topic, `*.zsh` files in a topic are loaded by the shell, `*.symlink`
files are linked into `$HOME`, and `install.sh` files are run by `bin/dot`.

Supported: macOS 27 Golden Gate on Apple Silicon (primary) and Ubuntu 24.04
(secondary, headless).

## Install on a fresh Mac

Run bootstrap as your normal administrator account, not with `sudo`; it
asks for your password when an installer needs it.

1. Install the Command Line Tools, which provide Git. The command returns
   before the installer finishes, so wait for it:

   ```sh
   xcode-select --install
   ```

2. Clone into the directory where the checkout will stay; the dotfile links
   point into it. Clone rather than downloading the ZIP so `git pull` works
   later:

   ```sh
   git clone https://github.com/D-Land/dotfiles.git ~/code/dotfiles
   cd ~/code/dotfiles
   ```

3. Optional: create `~/.localrc`. An ordinary install can skip this step:
   bootstrap asks for your Git name and email when it has none, and the
   file can be added at any time.

   ```sh
   [ -e ~/.localrc ] || cp .localrc.template ~/.localrc
   ```

   `~/.localrc` holds machine-local settings: tokens, the
   [variables](#interactive-and-unattended-runs) that change what bootstrap
   does, and the Git identity for an unattended run, which cannot ask. It
   is sourced by both bash (bootstrap) and zsh (your shell), so it must
   stay POSIX: plain `VAR=value` and `export` lines only. Bootstrap never
   writes the template's placeholder identity: an interactive run asks for
   the real values, and an unattended run stops at the Git step unless
   `~/.gitconfig.local` already holds them.

4. Run bootstrap with the system Bash:

   ```sh
   /bin/bash script/bootstrap
   ```

   It installs Homebrew and the core tools, configures your Git identity
   and login shell, links the dotfiles, installs the applications in
   [homebrew/Brewfile.apps](homebrew/Brewfile.apps), and applies the macOS
   settings, including rebuilding the Dock. `export DOTFILES_INSTALL_APPS=0`
   in `~/.localrc` skips the applications. See
   [what gets installed](#what-gets-installed) for the rest.

   At a dotfile conflict, `b` backs up the existing file and `B` backs up
   every remaining one; an empty answer skips the link, and overwrite
   deletes the old file.

   Bootstrap ends with **All installed.** If it reports a failure or
   warnings, fix what it named and use its retry command. Rerunning
   bootstrap is supported, but can upgrade core packages and reapplies the
   macOS settings. It also reinstalls Command Line Tools that a macOS
   upgrade invalidated.

5. Open a new terminal and check the result:

   ```sh
   echo "$DOTFILES_ROOT"
   git config --global --includes user.name
   git config --global --includes user.email
   command -v brew nvim
   ```

   Then finish the sign-ins and permissions under
   [After installing](#after-installing).

## Install on Ubuntu 24.04

Install Git (`sudo apt-get install -y git`), then clone, optionally create
`~/.localrc`, and run `/bin/bash script/bootstrap` as above. Bootstrap needs
root or sudo to install packages. Interactive bootstrap installs zsh and can
change your login shell; for an unattended run, install zsh and make it your
login shell first, because bootstrap refuses to change it under
`NONINTERACTIVE=1`.

## Interactive and unattended runs

Interactively, bootstrap prompts for a missing Git identity and asks how to
resolve a symlink conflict (skip, overwrite, backup, each with an "all"
form; empty input skips). It asks separately before adding its include to
an existing `~/.gitconfig`.

Set `NONINTERACTIVE=1` for unattended runs over SSH or in a container.
Bootstrap does not prompt, change the login shell, launch the Command Line
Tools installation dialog, or restart Safari. It checks that the login
shell is zsh before installing Linux packages. Supply missing Git identity
fields through `GIT_AUTHORNAME` and `GIT_AUTHOREMAIL` in the environment or
`~/.localrc`; a valid `~/.gitconfig.local` already supplies them.

Package installation and Command Line Tools require root or passwordless
sudo. A first Homebrew install and the optional applications pass require
passwordless sudo as a regular user. Applications are skipped unless
`DOTFILES_INSTALL_APPS=1`.

Conflicting `*.symlink` destinations, such as `~/.zshrc`, stop an unattended
run, and so does an existing `~/.gitconfig` that lacks the include described
under [Git, editor and terminal](#git-editor-and-terminal). The Neovim,
Ghostty and `~/.local/bin` link installers instead back up conflicts
automatically. macOS defaults still run, and Dock, Finder and
SystemUIServer are restarted if running.

`~/.localrc` may set the variables below; bootstrap exports whatever it
sets. It cannot change `DOTFILES_ROOT`, which every script derives from its
own location, and it cannot turn a bootstrap run started with
`NONINTERACTIVE=1` back into an interactive one. Use `export` for settings
that `bin/dot` should inherit from a new zsh session; `bin/dot` does not
source `~/.localrc` itself.

| Variable | Meaning |
| --- | --- |
| `NONINTERACTIVE` | `1` never prompts; `0` or unset is interactive; anything else is refused. |
| `GIT_AUTHORNAME`, `GIT_AUTHOREMAIL` | Git identity. |
| `GIT_CREDENTIAL_HELPER` | Override the default helper (`osxkeychain` on macOS, `cache` elsewhere). |
| `DOTFILES_INSTALL_APPS` | `0` or `1`; whether `bin/dot` installs the applications Brewfile. Default `1`, or `0` under `NONINTERACTIVE`. |
| `DOTFILES_SAFARI_RESTART` | `prompt` (default), `always` or `never`; whether the defaults step restarts Safari. Never under `NONINTERACTIVE`. |
| `GMB_PREFIX` | Pattern used by `gmb` to filter branch names, default `dl/`. |
| `PROJECTS` | Projects root for `c <tab>`, default `~/code`. |
| `NO_COLOR` | Suppress colour in the log output. |
| `CLT_TIMEOUT` | Seconds bootstrap polls for usable Command Line Tools after the install command returns, default 1800. Does not limit the download command. |
| `VM_TIMEOUT` | Watchdog for the Tart VM test run, including the manual inspection pause, in seconds; default 5400. Does not apply to `vm-base`. |

`script/bootstrap` and `bin/dot` return 0 on completion, 1 when a required
step fails and stops the run, and 2 when core work completes with optional
failures. The applications pass is optional to `bin/dot`; running
`homebrew/install.sh --apps` directly returns 1 on failure. Non-Safari
defaults failures produce status 2 after the remaining settings are tried.
Safari failures are reported but do not change the exit status. The test
runner treats any failed assertion or nonzero VM bootstrap status as a
test failure, including status 2.

## What gets installed

**Core packages** are listed in [homebrew/Brewfile](homebrew/Brewfile) for
macOS and `UBUNTU_PACKAGES` in [linux/install.sh](linux/install.sh) for Ubuntu.
The macOS core pass runs `brew update` and `brew bundle`, which can upgrade
formulae. Ubuntu links `fdfind` as `fd` under `~/.local/bin` unless `fd` is
already on PATH. Gitleaks must be installed separately on Ubuntu to run
`script/test secrets` or `all`.

**Neovim on Ubuntu** comes from the GitHub release tarball into
`~/.local/nvim`; the installer requires version 0.11.2 or later. An adequate
`nvim` already on PATH or at `~/.local/bin/nvim` is left alone.

**Applications**, macOS only, are listed in
[homebrew/Brewfile.apps](homebrew/Brewfile.apps). The apps pass trusts its
named taps and uses `--no-upgrade` to preserve installed application versions.
On Apple Silicon it also installs Rosetta 2 for Docker Desktop. Retry with
`homebrew/install.sh --apps`.

Two things arrive over HTTPS without an independent checksum and are then
run: the Homebrew installer at `HEAD` and, on Ubuntu, the latest Neovim
release. If that is not acceptable on a machine, install them by hand
first; bootstrap skips the Homebrew installer when brew is present and
skips the Neovim download when the existing binary meets its minimum version.

**macOS settings** are reapplied on every run of `bin/dot`. The Dock is
rebuilt from scratch each time from the applications `osx/dock.defaults.sh`
names and finds installed, so add a tile there rather than by hand. Desktop
widgets are hidden in the normal layout and in Stage Manager. When Rectangle
is installed, its launch-on-login preference is turned on; Rectangle
registers the login item itself the first time it runs. Bootstrap does not
open it or grant Accessibility. Open it once and allow access when it asks.

| Script | Job |
| --- | --- |
| `script/bootstrap` | The first-run and re-run entrypoint above. |
| `bin/dot` | `script/install`, then on macOS the apps pass and the defaults. Run it any time to catch up; on Ubuntu the apt set and Neovim belong to bootstrap, so rerun that for those. |
| `script/install` | Every topic's `install.sh` in a fixed order. Skips `homebrew/install.sh` off macOS and `linux/install.sh` always. |
| `linux/install.sh` | The Ubuntu apt set, the Neovim tarball and the `fd` link. Runs once per bootstrap invocation, after the unattended login-shell check. |
| `homebrew/install.sh` | Homebrew itself if missing, then the core Brewfile. `--apps` runs the applications Brewfile. |
| `osx/set-defaults.sh` | The `osx/*.defaults.sh` fragments, each setting reported on its own. Also `bin/set-defaults`. |

## Git, editor and terminal

Bootstrap creates a regular `~/.gitconfig` so `git config --global` writes
stay out of the checkout. It includes `~/.gitconfig.shared`, a link to
`git/gitconfig.shared.symlink`. The shared file includes `~/.gitconfig.local`,
where bootstrap fills in missing or placeholder values for `user.name`,
`user.email` and `credential.helper`.

A regular `~/.gitconfig` that already exists is kept: bootstrap offers to add
the include at its top, so the settings in it still override the shared
ones. No answer at a dotfile conflict, "overwrite all" included, removes it.

When upgrading from the old bootstrap, keep the existing `~/.gitconfig`
link in place and rerun bootstrap. It recovers those three settings from
the old generated `git/gitconfig.symlink` before replacing the link. The
original file stays ignored and untouched. Copy any additional personal
settings from it to `~/.gitconfig.local`.

The shell defaults empty or unset `EDITOR` and `VISUAL` to `nvim`, and
aliases `vim` to it when installed. Git separately sets `core.editor=nvim`.
`nvim/install.sh` links `~/.config/nvim` to the `nvim/` directory here. The
first launch checks out lazy.nvim and LazyVim at their locked commits before
installing the other plugins from `nvim/lazy-lock.json`. The macOS core
packages include the Tree-sitter CLI so parser builds can start immediately.
Use `:Lazy restore` to align an existing installation with the lockfile.
To update plugins, run `:Lazy update`, then review and commit the changes. LazyVim
extras are recorded under Neovim's state directory, outside the checkout.

Ghostty is the terminal. `ghostty/install.sh` links
`~/.config/ghostty/config` to `ghostty/config` on both platforms. The app
itself is installed only by the macOS applications pass; Ubuntu gets the
config link only.

## Tests

```sh
/bin/bash script/test lint       # shellcheck, bash 3.2 parse, file modes, zsh -n
/bin/bash script/test unit       # isolated cases; some skip based on host state
/bin/bash script/test validate   # repository invariants and sandboxed linking
/bin/bash script/test secrets    # gitleaks over history and the working tree
/bin/bash script/test all        # the four above
/bin/bash script/test docker ubuntu   # bootstrap inside test/Dockerfile.ubuntu
/bin/bash script/test vm         # bootstrap inside a pristine macOS VM (Tart)
/bin/bash script/test vm --apps  # comprehensive pristine run, including applications
```

Run these commands from the checkout you want to test. Prerequisites:
shellcheck for lint, gitleaks for secrets, and zsh for shell checks (skipped
if absent). Brewfile parsing is skipped when brew is absent. Docker needs
a running Docker Desktop or Linux daemon. Tart needs an Apple Silicon Mac;
the runner checks for macOS 13 or later. Budget storage for the image
(roughly 25 GB on first download), guest installs and any retained VMs.
There is no hosted CI.

On macOS use `/bin/bash` to exercise Bash 3.2; `/bin/bash` on Ubuntu is
newer. Check the skipped count as well as the exit status. `all` runs lint,
unit, validate and secrets only; run Docker and VM tests separately. The
container and VM receive the current working tree, including uncommitted
edits, excluding the paths in `.dockerignore`.

The Ubuntu container also runs lint and the unit suite using Ubuntu's Bash,
so differences from macOS Bash 3.2 are covered by the Docker command.

See [the VM test guide](test/README.md) for pristine and reusable-base runs,
applications, GUI inspection, and retaining or cleaning up a test VM.

`script/test secrets` runs gitleaks over the full history and the working
tree with `.gitleaks.toml`. History is never rewritten to satisfy the
scanner.

## After installing

- Sign in to 1Password, Dropbox and the other applications by hand.
- Open Rectangle and grant Accessibility when prompted; that first launch
  also registers it to start at login.
- Open `nvim` once and let its plugins install, then run `:checkhealth`.
- Authenticate when Git prompts on the first HTTPS push. macOS uses
  `osxkeychain`; Ubuntu defaults to the temporary in-memory `cache` helper.
- If the login shell ever ends up broken, recover with
  `chsh -s /bin/bash`. If `~/.zshrc` ever points at a checkout that moved,
  `rm ~/.zshrc` and rerun bootstrap.

To update later, pull and rerun bootstrap from the checkout:

```sh
cd ~/code/dotfiles && git pull --ff-only && /bin/bash script/bootstrap
```

## Components

- **bin/**: on `PATH` everywhere.
- **topic/\*.zsh**: loaded into the shell; `path.zsh` files first,
  `completion.zsh` files last, after `compinit`.
- **topic/\*.symlink**: linked into `$HOME` without the extension.
- **topic/install.sh**: run by `script/install`, mode 0755.

## Conventions

- Bash scripts run under bash 3.2 and use `name () {` and `[ ]`.
  Scripts intended to be sourced for their functions guard execution with
  `BASH_SOURCE`. Bootstrap and the installers that use the shared exit
  backstop arm it when executed. Small commands and test drivers can run
  directly at the top level.
- zsh files use `name() {` and `[[ ]]`, and single-quoted aliases unless
  the body needs expansion or contains a single quote.
- Every `shellcheck disable` carries a reason.
- Tests record results only through the `assert_*` helpers; `t_pass` and
  `t_fail` are for checks that print extra diagnostic lines, `t_skip` for
  skips. One unit file per component.

## Thanks

Forked long ago from [Zach Holman's dotfiles](https://github.com/holman/dotfiles),
which in turn credit [Ryan Bates](https://github.com/ryanb/dotfiles).
