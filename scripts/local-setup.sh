#!/usr/bin/env bash
# Set up THIS machine from the dotfiles repo:
#   1. install system packages from packages/<distro>.txt with the distro package manager
#   2. home-manager switch --flake <repo>#<config>
#
# Not to be confused with `deploy` (deploy/deploy.sh), which rsyncs a project to a REMOTE host.
#
# Usage: scripts/local-setup.sh [options]
#   -n, --dry-run        print the commands without running them
#   --packages-only      only install system packages
#   --home-only          only run home-manager switch
#   -c, --config NAME    homeConfigurations name (default: $USER)
#   -h, --help           show this help

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HM_CONFIG="${USER:-$(id -un)}"
DRY_RUN=0
DO_PACKAGES=1
DO_HOME=1

die() { printf 'local-setup: %s\n' "$*" >&2; exit 1; }
info() { printf '==> %s\n' "$*"; }
usage() { sed -n '2,/^$/{s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; }

run() {
  printf '+ %s\n' "$*"
  ((DRY_RUN)) || "$@"
}

while (($#)); do
  case "$1" in
  -n | --dry-run) DRY_RUN=1 ;;
  --packages-only) DO_HOME=0 ;;
  --home-only) DO_PACKAGES=0 ;;
  -c | --config)
    [[ $# -ge 2 ]] || die "$1 needs a value"
    HM_CONFIG="$2"
    shift
    ;;
  -h | --help) usage; exit 0 ;;
  *) die "unknown option: $1 (see --help)" ;;
  esac
  shift
done

# ---------- 1. system packages ----------
install_packages() {
  [[ -r /etc/os-release ]] || die "cannot read /etc/os-release"
  # shellcheck disable=SC1091
  . /etc/os-release
  [[ "${ID:-}" == nixos ]] && die "this is NixOS; system packages belong in the NixOS configuration, not here"

  local family list
  case " ${ID:-} ${ID_LIKE:-} " in
  *" arch "*) family=arch ;;
  *" debian "* | *" ubuntu "*) family=debian ;;
  *" fedora "*) family=fedora ;;
  *) die "unsupported distro: ${ID:-unknown} (ID_LIKE=${ID_LIKE:-})" ;;
  esac

  list="$REPO/packages/$family.txt"
  [[ -r "$list" ]] || die "no package list for this distro: $list"

  # Drop comments and blank lines, one name per line
  local pkgs
  pkgs="$(sed -e 's/#.*//' -e 's/[[:space:]]//g' -e '/^$/d' "$list")"
  [[ -n "$pkgs" ]] || { info "no packages listed in $list"; return 0; }

  info "installing system packages from ${list#"$REPO"/}"
  case "$family" in
  arch)
    printf '+ sudo pacman -S --needed - < %s\n' "${list#"$REPO"/}"
    ((DRY_RUN)) || sudo pacman -S --needed - <<<"$pkgs"
    ;;
  debian)
    local -a names
    mapfile -t names <<<"$pkgs"
    run sudo apt-get install -y "${names[@]}"
    ;;
  fedora)
    local -a names
    mapfile -t names <<<"$pkgs"
    run sudo dnf install -y "${names[@]}"
    ;;
  esac
}

# ---------- 2. home-manager ----------
switch_home() {
  # -b: move a pre-existing unmanaged file (e.g. ~/.config/niri/config.kdl on first run)
  # aside as <file>.hm-bak instead of aborting the switch.
  local -a args=(switch -b hm-bak --flake "$REPO#$HM_CONFIG")
  info "home-manager switch (config: $HM_CONFIG)"
  if command -v home-manager >/dev/null; then
    run home-manager "${args[@]}"
  elif command -v nix >/dev/null; then
    # First run on a fresh machine: home-manager is not installed yet
    run nix run home-manager/master -- "${args[@]}"
  else
    die "neither home-manager nor nix is installed; install Nix first"
  fi
}

((DO_PACKAGES)) && install_packages
((DO_HOME)) && switch_home
info "done$( ((DRY_RUN)) && echo ' (dry run, nothing changed)')"
