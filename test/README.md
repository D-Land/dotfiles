# macOS VM verification

`script/test vm` clones the vanilla macOS 27 Golden Gate image, streams the
checkout in over ssh into a directory whose path contains a space, runs
bootstrap unattended (so it installs the Command Line Tools and Homebrew
itself), runs `test/tart-assert.sh` inside the VM, and deletes the test VM
afterwards. Before the test harness sets up PATH, a clean login shell checks
that it picks Homebrew Git. The suite also starts Neovim headlessly, checks
each installed plugin against the original lockfile, waits for the Bash and
Markdown parsers, and checks that the lockfile is unchanged. This step needs
network access to GitHub for the plugins and parser sources.

The assertions run bootstrap a second time and compare links, package names,
and the timestamps of the Git identity file and Rectangle's preferences
file. This does not prove that nothing changed: core packages may upgrade
and defaults are reapplied.
The cached source image and any `dotfiles-base` VM remain on the host. Flags:

| Flag | Effect |
| --- | --- |
| `--from-base` | Clone `dotfiles-base` instead of the vanilla image, skipping the initial Command Line Tools and Homebrew installs. |
| `--apps` | Also run the applications pass (`DOTFILES_INSTALL_APPS=1`). Installs missing casks and tart inside the guest. |
| `--gui` | Show the VM's display. Combine with `--interactive` to inspect it after the checks. |
| `--interactive` | Pause after successful checks; retain the VM on failure or interruption. `vm-interactive` is shorthand for `vm --interactive`. |

For the comprehensive automated fresh-Mac check, run:

```sh
/bin/bash script/test vm --apps
```

This starts from the vanilla image without a prepared base, installs Command
Line Tools, Homebrew, core tools and applications, checks Rosetta and the
Rectangle login setting, and verifies a second bootstrap run. It is separate
from `script/test all`. It tests unattended installation with passwordless
sudo in the guest; Apple's interactive installer dialog, Git cloning and
the GUI checks below still need separate verification.

For faster iteration, build the base once on the host, then test a clone:

```sh
/bin/bash script/test vm-base
/bin/bash script/test vm --from-base
```

`vm-base` refuses to overwrite an existing base. To rebuild one, stop it if
running, delete `dotfiles-base` with `tart delete dotfiles-base`, and run
`vm-base` again. A failed provisioning attempt can leave an incomplete base;
delete that before retrying. Use pristine `vm` for changes to the initial
Command Line Tools or Homebrew installation paths.

**Manual verification with a GUI.** To check the Dock, Rectangle, Ghostty
or anything else by eye, run the suite interactively with a window:

```sh
/bin/bash script/test vm-interactive --gui --apps
```

Run that command in a foreground host terminal with stdin open. Add
`--from-base` for faster iteration. Without `--apps`, core tools and config
links are still installed, but Ghostty and Rectangle are absent from a
pristine guest. Wait for the successful assertions and inspection prompt
before making manual changes; they could otherwise affect the second-run
checks. Log into the guest window as `admin` with password `admin`.

Check the following **inside the guest**:

1. **Shell and Git.** Open a new Terminal window. Confirm the custom zsh
   prompt appears without startup errors. Run `echo "$DOTFILES_ROOT"` and
   `readlink ~/.zshrc`; both should point into
   `~/Dotfiles Checkout/dotfiles` (the link ends in `zsh/zshrc.symlink`).
   Run `git config user.name` and `git config user.email`; expect `VM Tester`
   and `vm@dotfiles.invalid`.
2. **Dock and Finder.** Reveal the auto-hidden Dock on the left. Its pinned
   apps should be Messages, Google Chrome and Ghostty when installed, with
   no recent-apps section. Open a new Finder window and check list view,
   path/status bars and filename extensions. Check that desktop widgets
   are hidden, including when Stage Manager is enabled.
3. **Ghostty and Neovim.** With `--apps`, open Ghostty and confirm Monokai
   Soda, 13-point text, the custom shell prompt and no config errors. Open a
   file in `nvim` and run `:checkhealth`. Inspect reported errors and check
   whether any optional tools or providers matter for your workflow.
4. **Rectangle.** With `--apps`, open Rectangle and grant Accessibility in
   System Settings > Privacy & Security > Accessibility. Use a Rectangle
   menu action to move a window. Its settings should show "Launch on login"
   ticked, and it should be listed under System Settings > General > Login
   Items & Extensions > Open at Login. To test automatic startup, first
   keep the VM using Ctrl-C in the host terminal, then log out and back
   into the guest. Rectangle should start without opening it manually.
5. **Safari.** Its preference writes may be skipped over SSH. For a manual
   retry, grant Full Disk Access to the guest Terminal, reopen Terminal,
   and run `NONINTERACTIVE=1 /bin/bash "$DOTFILES_ROOT/osx/set-defaults.sh"`.
   Quit and reopen Safari yourself, then check the Develop and Debug menus.
   This command also reapplies the other macOS defaults.

Test trackpad gestures, scrolling direction and battery percentage on a
physical Mac; a VM does not establish that those hardware settings work.

At the host inspection prompt, Enter **or EOF** deletes the test VM.
Ctrl-C keeps it running and prints its name and SSH command; `VM_TIMEOUT`
also covers this pause, and an interactive timeout retains the VM. If
driving the runner in the background, use TERM on the `test/tart-vm.sh`
process to keep it; inherited SIGINT may be ignored. Closing the VM window
stops the guest and can fail an active test run.

For a retained VM, save the printed SSH command. Use `tart list` to find
its exact name, `tart stop NAME` to stop it, and `tart run NAME` to reopen
its display. When finished, stop it and run `tart delete NAME`. The retained
temporary directory holding the SSH key also remains; remove that directory
after deleting the VM.
