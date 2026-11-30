#!/usr/bin/env bash
# Set up THIS machine from the dotfiles repo:
#   1. install system packages from packages/<distro>.txt with the distro package manager,
#      then set up rootless podman (subuid/subgid, user podman.socket, /run/docker.sock
#      link) if podman is installed
#   2. install system/nix.conf as /etc/nix/nix.conf and restart nix-daemon
#   3. home-manager switch --flake <repo>#<config>
#
# Not to be confused with `deploy` (deploy/deploy.sh), which rsyncs a project to a REMOTE host.
#
# Usage: scripts/local-setup.sh [options]
#   -n, --dry-run        print the commands without running them
#   --packages-only      only install system packages
#   --nix-only           only install /etc/nix/nix.conf
#   --home-only          only run home-manager switch
#   -c, --config NAME    homeConfigurations name (default: $USER)
#   -h, --help           show this help

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HM_CONFIG="${USER:-$(id -un)}"
DRY_RUN=0
DO_PACKAGES=1
DO_NIX=1
DO_HOME=1

die() { printf 'local-setup: %s\n' "$*" >&2; exit 1; }
info() { printf '==> %s\n' "$*"; }
usage() { sed -n '2,/^$/{s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; }

only() { DO_PACKAGES=0 DO_NIX=0 DO_HOME=0; printf -v "$1" 1; }

run() {
  printf '+ %s\n' "$*"
  ((DRY_RUN)) || "$@"
}

while (($#)); do
  case "$1" in
  -n | --dry-run) DRY_RUN=1 ;;
  --packages-only) only DO_PACKAGES ;;
  --nix-only) only DO_NIX ;;
  --home-only) only DO_HOME ;;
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

# Rootless podman for `devenv container run`: give $USER subordinate IDs and start
# the user podman.socket, which DOCKER_HOST (home.nix) points docker clients at.
setup_podman() {
  command -v podman >/dev/null || ((DRY_RUN)) || { info "skipping podman setup: podman not installed"; return 0; }
  local user="${USER:-$(id -un)}"
  if grep -q "^$user:" /etc/subuid 2>/dev/null && grep -q "^$user:" /etc/subgid 2>/dev/null; then
    info "$user already has subuid/subgid ranges"
  else
    info "adding subuid/subgid ranges for $user"
    run sudo usermod --add-subuids 100000-165535 --add-subgids 100000-165535 "$user"
    run podman system migrate
  fi
  if systemctl --user is-enabled --quiet podman.socket 2>/dev/null; then
    info "user podman.socket is already enabled"
  else
    info "enabling user podman.socket"
    run systemctl --user enable --now podman.socket
  fi
  link_docker_sock "$user"
}

# podman-docker links /run/docker.sock to the rootful /run/podman/podman.sock, which is
# not running. skopeo's docker-daemon: transport (used by `devenv container copy|run`)
# ignores DOCKER_HOST and always dials /var/run/docker.sock, so point that link at the
# user's rootless socket. A file of the same name in /etc/tmpfiles.d overrides
# /usr/lib/tmpfiles.d/podman-docker.conf.
link_docker_sock() {
  local user="$1" dst=/etc/tmpfiles.d/podman-docker.conf tmp
  local want="L+ /run/docker.sock - - - - /run/user/$(id -u "$user")/podman/podman.sock"
  if [[ "$(cat "$dst" 2>/dev/null)" == "$want" ]]; then
    info "$dst already links docker.sock to the rootless socket"
  else
    info "linking /run/docker.sock to the rootless podman socket via $dst"
    tmp="$(mktemp)"
    printf '%s\n' "$want" >"$tmp"
    run sudo install -m 0644 "$tmp" "$dst"
    rm -f "$tmp"
  fi
  # L+ replaces the symlink if it already exists; create it now instead of at next boot.
  run sudo systemd-tmpfiles --create "$dst"
}

# ---------- 2. nix daemon config ----------
install_nix_conf() {
  local src="$REPO/system/nix.conf" dst=/etc/nix/nix.conf
  [[ -d /etc/nix ]] || { info "skipping nix.conf: /etc/nix not found (install Nix first)"; return 0; }
  if cmp -s "$src" "$dst"; then
    info "/etc/nix/nix.conf is up to date"
    return 0
  fi
  info "installing system/nix.conf as $dst"
  # Keep the installer's original once, so it can be restored by hand.
  if [[ -e "$dst" && ! -e "$dst.orig" ]]; then
    run sudo cp -p "$dst" "$dst.orig"
  fi
  run sudo install -m 0644 "$src" "$dst"
  run sudo systemctl restart nix-daemon
}

# ---------- 3. home-manager ----------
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

if ((DO_PACKAGES)); then install_packages; setup_podman; fi
if ((DO_NIX)); then install_nix_conf; fi
if ((DO_HOME)); then switch_home; fi
info "done$( ((DRY_RUN)) && echo ' (dry run, nothing changed)')"
