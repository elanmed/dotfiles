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

---

## `neovim/.config/nvim/bootstrap.sh`

### 40. Rust/stylua steps cannot report failure — high

`h_run_quiet "install stylua" cargo install stylua --features luajit` (123) has no `command -v
stylua` guard (it recompiles every bootstrap) and its non-zero status is discarded, so the script
exits 0 with no stylua.

### 41. Smaller nvim-bootstrap issues — medium/low

- `nvvm update >/dev/null` (67) assumes `~/.local/bin/nvvm` is already on PATH (i.e. the `neovim`
  stow package is applied); errors are not checked and the preceding `h_echo doing "installing
nightly"` is misleading when nvvm is missing.
- `h_run_quiet "update plugins" nvim --headless -c "packupdate!" -c "qa"` (68) likewise prints and
  continues on failure.
- `desktop_env` is parsed and validated (14-62) and then never used — a dead parameter (the argument
  is accepted, so a caller can't tell the per-environment branches were dropped).
- `tar --extract` (107) has no check that the expected `bin/lua-language-server` actually appeared,
  and `log/` inside the release dir is wiped by the `rm -rf` on every run.
