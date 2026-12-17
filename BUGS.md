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

### 21. macOS fonts copy can fail silently — medium

`bootstrap.sh:85-88`: `cp -r "$font_dir" "$HOME/Library/Fonts/"` with no `mkdir -p` (fresh mac
accounts) and no status check.

### 22. Terminfo fetch leaks its temp file — medium

`bootstrap.sh:92-96`: the `&&` chain stops on the first failure, leaving `$tempfile` behind and
continuing with a missing terminfo entry and no warning.

### 23. Smaller `bootstrap.sh` issues — low

- `installed_packages` is truncated at 56-61 before any installs happen, and `installed_packages_prev`
  is only written when the file already exists, so the "diff prev log and current log" step (137-140)
  is meaningless on first run and misleading on later runs given bug 1.
- `zsh -c "zcompile '$file'"` (154-157) interpolates the path into a single-quoted shell string
  (breaks on a quote in the path) and discards failures.
- `h_run_quiet "install node" nvm install node` only works because `nvm` is a sourced _function_ and
  `h_run_quiet` invokes it in the current shell without a subshell; that also means the PATH change
  leaks out of a "quiet" helper. Fragile if it is ever wrapped in a subshell or pipeline.
- The exit status of `bash "$HOME/.dotfiles/neovim/.config/nvim/bootstrap.sh"` (135) is ignored.
- `chsh -s "$(command -v zsh)"` does not verify `command -v zsh` returned anything.

---

## `uninstall.sh`

### 24. It removes `zsh` and `podman` — high

`installed_packages` contains `zsh` (logged by bootstrap) and `podman`; the loop removes them in
file order, so `zsh` goes first — while the user's login shell _is_ zsh — and the podman machine is
left behind. There is no `h_has_package` gate, no confirmation, and no protection for packages the
system needs.

### 25. The read loop shares stdin with the commands it runs — high

`uninstall.sh:55-57`: `while read` feeds from `installed_packages` while `sudo dnf remove` /
`apt-get remove` / `brew uninstall` inherit that same stdin. Anything that prompts on stdin eats
the remainder of the package list, silently skipping packages. Add `< /dev/null` to the
`h_uninstall_package` call (or `exec 3<file; read -u 3`).

### 26. It only undoes the package-manager half — medium

Nothing reverses: the stow symlinks (`stow -D`), `~/.local/bin/{fd,bat,nvim}`,
`/etc/keyd/default.conf`, `~/.terminfo`, `~/Library/Fonts/*`, `~/.local/share/nvvm`, `~/.bun`,
`~/.cargo`/rustup, `~/.config/nvim/language_servers`, the nvm node versions, or the `.zwc`
compilations. `installed_packages` is never rewritten either, so a second run re-attempts everything
(and, with the duplicate `fzf` entry from bug 1, runs `brew uninstall fzf` twice).

### 27. Smaller `uninstall.sh` issues — low

- No `-d`/desktop_env argument, so it cannot know which stow packages to remove (bug 26).
- Failures (package not installed, sudo denied) are printed and ignored; the script's exit status is
  the last command's, so it reports success either way.

---

## `scripts/.local/bin/fdcat`

### 28. `--type file` skips symlinks, which is everything in `$HOME` — medium

`fdcat:3`. `fd --type file` matches regular files only, so `fdcat` run over stowed dotfiles (e.g.
`~/.zshrc -> .dotfiles/zsh/.zshrc`) finds nothing. Use `--type file --type symlink`.

### 29. Arguments are not defended with `--` — medium

`fdcat:3` puts `"$@"` straight before `--exec`. A lone path is treated by fd as a _pattern_
(`fdcat ~/.dotfiles` → `The search pattern '...' contains a path-separation character and will not
lead to any search results`), and any pattern beginning with `-` is parsed as a flag
(`fdcat -weird` → `unexpected argument '-w'`). Needs `--` plus a documented `fdcat . <path>` form
(verified both failures).

### 30. Binary and no-trailing-newline files — low

`cat "$1"` dumps binaries raw, and the leading `\n` in the `printf` hides whether a file ended with
a newline.

---

## `neovim/.config/nvim/bootstrap.sh`

### 36. The working Lua language server is deleted before verification — high

`neovim/.config/nvim/bootstrap.sh:96` runs `rm -rf "$lua_ls_dir"` before the download and the
checksum check, so a network failure, a `jq` hiccup or a hash mismatch leaves the machine with no
language server at all. Download to a temp file, verify, extract to a temp dir, then swap.

### 37. Checksum verification fails when the API has no `digest` — high

`bootstrap.sh:86,103-107` relies on the GitHub release asset's `digest` field. For assets without
one, `jq` yields `null` (or nothing) and `[[ $actual_sha != "$expected_sha" ]]` is always true: the
download is deleted and the script exits 1. Add a specific error message when there's no digest

### 39. The LuaLS download is not checked — high

`bootstrap.sh:98`: `curl --silent --location --output "$lua_ls_tar" "$download_url"` has no `--fail`
and no status check; a 404/500 HTML body is written into the tarball, `tar` fails, `set -e` is off,
and the script continues to install rustup on top of a broken install.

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
