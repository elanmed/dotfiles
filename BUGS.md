# BUGS

Bug hunt over `_helpers.sh`, `_install_packages.sh`, `_stow.sh`, `bootstrap.sh`, `uninstall.sh`,
`scripts/.local/bin/fdcat` (plus its sibling `cat_dir`), and `neovim/.config/nvim/bootstrap.sh`.

Verified by reading the scripts and, where cheap, by running the code (`cat_dir --help`,
`cat_dir` symlink handling, `base64` wrapping, `stow` default target, `fdcat` argument handling).

---

## `bootstrap.sh`

### 19. The zsh login-shell check can loop or misfire — medium

`bootstrap.sh:69-75`. `$SHELL` is only updated by `chsh` at the next login, so re-running in the
same terminal re-`chsh`es and exits 0 again; and with `$SHELL` unset (some containers/CI) the check
always takes the `chsh` path. `chsh` also fails if `$(command -v zsh)` isn't listed in
`/etc/shells`, which is not checked. Using `exit 0` for the "please re-run" path also makes it
indistinguishable from success for CI (the Containerfiles set `ENV SHELL=/usr/bin/zsh` to dodge it).

### 20. macOS podman machine setup is not idempotent and hides its errors — medium

`bootstrap.sh:101-104`. `podman machine init` fails if the machine exists, `start` fails if it is
already running, both errors go to `/dev/null`, and neither status is checked — a genuine failure is
indistinguishable from a no-op. Guard on `podman machine inspect` / `|| true` and surface failures.
