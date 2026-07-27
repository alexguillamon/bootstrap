#!/usr/bin/env bash
#
# Bootstrap a fresh machine.
#
#   curl -fsSL https://raw.githubusercontent.com/alexguillamon/bootstrap/main/bootstrap.sh | bash
#
# Installs Nix, authenticates with GitHub, clones the dotfiles repo, then hands
# off to dotfiles/install which applies the actual configuration.
#
# Nothing is installed outside of /nix except the dotfiles clone. Every tool used
# here (git, gh) is run ephemerally via `nix run` and leaves no permanent trace.

set -euo pipefail

DOTFILES_REPO="https://github.com/alexguillamon/dotfiles.git"
DOTFILES_DIR="${DOTFILES_DIR:-$HOME/dev/personal/dotfiles}"
NIX_INSTALLER="https://install.determinate.systems/nix"

info() { printf '\033[1;32m[bootstrap]\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m[warn]\033[0m %s\n' "$1"; }
fail() { printf '\033[1;31m[error]\033[0m %s\n' "$1" >&2; exit 1; }

# ── Make prompts work under `curl | bash` ────────────────────────────
# When piped, stdin is the script itself, so `read` and any interactive
# login would consume the script or fail outright. Reattach to the terminal.
if [ ! -t 0 ]; then
  if [ -e /dev/tty ]; then
    exec </dev/tty
  else
    fail "No terminal available. Download and run directly:
  curl -fsSL https://raw.githubusercontent.com/alexguillamon/bootstrap/main/bootstrap.sh -o bootstrap.sh
  bash bootstrap.sh"
  fi
fi

case "$(uname -s)" in
  Darwin) OS=darwin ;;
  Linux)  OS=linux ;;
  *)      fail "Unsupported OS: $(uname -s)" ;;
esac
info "Detected $OS ($(uname -m))"

# ── Nix ──────────────────────────────────────────────────────────────
# The Determinate installer is a self-contained binary. It does not need
# Xcode Command Line Tools on macOS, and we never invoke Apple's /usr/bin/git
# stub (which would trigger the CLT prompt) because git comes from nix below.
if ! command -v nix >/dev/null 2>&1; then
  info "Installing Nix..."
  curl --proto '=https' --tlsv1.2 -sSf -L "$NIX_INSTALLER" | sh -s -- install --no-confirm
fi

# The installer sets up the daemon but the current shell has a stale PATH.
for profile in \
  /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh \
  "$HOME/.nix-profile/etc/profile.d/nix.sh"
do
  # shellcheck disable=SC1090
  [ -f "$profile" ] && . "$profile"
done

command -v nix >/dev/null 2>&1 \
  || fail "nix is not on PATH. Open a new shell and re-run this script."
info "Nix ready: $(nix --version)"

# Flakes may not be enabled in the default config yet.
nixrun() { nix --extra-experimental-features 'nix-command flakes' run "$@"; }

# ── GitHub authentication ────────────────────────────────────────────
# Needed because the dotfiles repo is private. gh is ephemeral; the persistent
# install comes later via the nix configuration.
if nixrun nixpkgs#gh -- auth status >/dev/null 2>&1; then
  info "Already authenticated with GitHub"
else
  info "Logging in to GitHub (a browser window will open)..."
  nixrun nixpkgs#gh -- auth login --hostname github.com --git-protocol https --web
fi

# ── Clone dotfiles ───────────────────────────────────────────────────
if [ -d "$DOTFILES_DIR/.git" ]; then
  info "Dotfiles already present at $DOTFILES_DIR"
else
  info "Cloning dotfiles into $DOTFILES_DIR..."
  mkdir -p "$(dirname "$DOTFILES_DIR")"

  # Feed the token through a throwaway credential helper rather than embedding
  # it in the clone URL or argv, so it never lands in the git remote or `ps`.
  token="$(nixrun nixpkgs#gh -- auth token)"
  [ -n "$token" ] || fail "Could not obtain a GitHub token."

  helper="$(mktemp)"
  chmod 700 "$helper"
  trap 'rm -f "$helper"' EXIT
  {
    printf '#!/bin/sh\n'
    printf 'echo username=x-access-token\n'
    printf 'echo password=%s\n' "$token"
  } >"$helper"

  nixrun nixpkgs#git -- -c "credential.helper=$helper" \
    clone "$DOTFILES_REPO" "$DOTFILES_DIR"

  rm -f "$helper"
  trap - EXIT
  unset token
fi

# ── Hand off ─────────────────────────────────────────────────────────
[ -x "$DOTFILES_DIR/install" ] || chmod +x "$DOTFILES_DIR/install"
info "Handing off to dotfiles/install"
echo
exec "$DOTFILES_DIR/install"
