# dotfiles

Personal Linux setup, managed with [Home Manager](https://github.com/nix-community/home-manager) as a Nix flake on a regular (non-NixOS) distro.

The split is deliberate:

- **Distro package manager** (pacman on Arch/Manjaro) installs anything that needs PAM, GPU drivers, system services or session files: niri, the DMS shell, fcitx5 and its GTK/Qt modules, the terminal.
- **Home Manager** owns user-level tools and config: shell, editor, CLI tools, fonts, dotfiles.

`scripts/local-setup.sh` runs both in order.

## Layout

```
flake.nix               flake inputs and homeConfigurations
home.nix                main Home Manager module
claude.nix              Claude Code settings, skills and MCP servers
claude/skills/          Claude Code skills linked into ~/.claude/skills
deploy/                 `deploy`: rsync a project to a REMOTE host (see deploy/README.md)
niri/config.kdl         niri compositor config
nvim/                   Neovim config (lazy.nvim)
packages/<distro>.txt   system packages for scripts/local-setup.sh
system/nix.conf         /etc/nix/nix.conf (nix daemon settings), installed by scripts/local-setup.sh
starship.toml           starship prompt (vendored bracketed-segments preset)
scripts/local-setup.sh  set up THIS machine: system packages + nix.conf + home-manager switch
```

## Setting up a machine

### Prerequisites

1. Nix with flakes enabled ([installer](https://nixos.org/download/)).
2. Clone the repo to **`~/dotfiles`**. The path matters: `nvim/` and `niri/config.kdl` are linked from there directly (see [Live-edited configs](#live-edited-configs)).

   ```sh
   git clone git@github.com:tangda773/dotfiles.git ~/dotfiles
   ```

3. A `homeConfigurations` entry for your login user in `flake.nix`. Existing ones:

   | Name          | Home directory     |
   |---------------|--------------------|
   | `kuangtatang` | `/home/kuangtatang` |
   | `kuangta`     | `/home/kuangta`    |

### Run the local setup

```sh
cd ~/dotfiles
scripts/local-setup.sh -n     # dry run: print the commands only
scripts/local-setup.sh        # system packages, /etc/nix/nix.conf, then home-manager switch
```

It does three things:

1. Installs `packages/<distro>.txt` with the distro package manager. On Arch/Manjaro this is `sudo pacman -S --needed -`, so packages already installed are skipped and reruns are safe. If `podman` is installed, it then sets up rootless podman: subuid/subgid ranges, the user `podman.socket`, and the `/run/docker.sock` link (see [Containers](#containers-devenv)).
2. Installs `system/nix.conf` as `/etc/nix/nix.conf` and restarts `nix-daemon`, skipped when the file is already identical. The installer's original is kept once as `/etc/nix/nix.conf.orig`. It trusts `@wheel` (so flakes and devenv can add binary caches) and turns on `auto-optimise-store`.
3. Runs `home-manager switch -b hm-bak --flake ~/dotfiles#$USER`. If `home-manager` is not installed yet, it uses `nix run home-manager/master` instead.

| Option              | Description                                   |
|---------------------|-----------------------------------------------|
| `-n, --dry-run`     | print the commands without running them       |
| `--packages-only`   | only install system packages                  |
| `--nix-only`        | only install `/etc/nix/nix.conf`              |
| `--home-only`       | only run `home-manager switch`                |
| `-c, --config NAME` | `homeConfigurations` name (default: `$USER`)  |
| `-h, --help`        | show help                                     |

Run it from a terminal: pacman reads the package list from stdin and then needs the terminal to ask for confirmation.

`-b hm-bak` matters on the first run: a file that exists but is not yet managed by Home Manager (for example a hand-written `~/.config/niri/config.kdl`) is renamed to `<file>.hm-bak` instead of aborting the switch.

### Day-to-day

After editing `home.nix` or anything it references:

```sh
nh home switch            # or: home-manager switch --flake ~/dotfiles#$USER
```

Add `-b hm-bak` if the switch complains that an existing file would be clobbered.

### Adding a system package

Add a line to `packages/arch.txt` (comments after `#` are allowed) and run `scripts/local-setup.sh --packages-only`. Only put packages there that should not come from Nix; user tools go in `home.packages` in `home.nix`.

Other distros: the script already detects Debian/Ubuntu (`apt-get`) and Fedora (`dnf`). Add `packages/debian.txt` or `packages/fedora.txt` with that distro's package names to use them. NixOS is refused on purpose: system packages belong in the NixOS configuration there.

## Live-edited configs

`nvim/` and `niri/config.kdl` are linked with `mkOutOfStoreSymlink`, so `~/.config/...` points straight at the files in `~/dotfiles` rather than at a read-only copy in the Nix store:

- edit them in the repo and the change applies right away (niri reloads its config on save; restart Neovim);
- no `switch` is needed after editing, only after adding a new link in `home.nix`.

For niri only `config.kdl` is linked, so `~/.config/niri/dms/` stays a normal directory that DMS can write to.

Check a niri change before saving it into the live config:

```sh
niri validate -c ~/dotfiles/niri/config.kdl
```

## Desktop

One machine, two sessions picked at login:

- **niri** (Wayland) with **DMS** (Dux Modular Shell, package `dux-shell`) providing the bar, notifications, tray, wallpaper and lock screen. DMS starts from `dms.service`, which is wanted by `niri.service`, so it only runs in the niri session.
  - `Super+Alt+L` locks the screen through DMS (`dms ipc call lock lock`); swaylock is not used.
  - Lock-before-suspend and idle timeouts are DMS settings (its settings UI, stored in `~/.config/dms/settings.json`), not managed here.
- **xfce4** (X11).

### Input method (fcitx5)

fcitx5 starts through XDG autostart (`/etc/xdg/autostart/org.fcitx.Fcitx5.desktop`) in both sessions, so it is not spawned from the niri config.

| Where           | Setting                                  | Why |
|-----------------|------------------------------------------|-----|
| `~/.xprofile` (xfce4) | `XMODIFIERS=@im=fcitx` only        | for XIM clients |
| niri `environment` | `QT_IM_MODULES "wayland;fcitx"`       | Qt uses the Wayland text-input protocol, falling back to fcitx |
| nowhere         | `GTK_IM_MODULE`, `QT_IM_MODULE`, `SDL_IM_MODULE` | on Wayland fcitx5 warns when these are set; GTK uses text-input-v3 directly |

If old values linger in the systemd user environment (`systemctl --user show-environment | grep IM_MODULE`), clear them once and log in again:

```sh
systemctl --user unset-environment GTK_IM_MODULE QT_IM_MODULE SDL_IM_MODULE
```

### Terminal

Alacritty comes from the distro (`/usr/bin/alacritty`); Home Manager only writes its config (`programs.alacritty.package = null`). A wrapper on `PATH` and the desktop entry both unset `WAYLAND_DISPLAY`, so Alacritty always runs under X11/XWayland.

kitty comes from nixpkgs (`programs.kitty`), with the same font, padding and login shell as Alacritty, and runs natively on Wayland. Nix GL programs find the host's drivers through `targets.genericLinux.gpu` (on by default with `targets.genericLinux.enable`), which needs a one-time root setup that links `/run/opengl-driver`:

```sh
sudo non-nixos-gpu-setup
```

Run it again whenever `home-manager switch` warns that the GPU drivers need an update.

## Containers (devenv)

`devenv container build|copy|run` ([docs](https://devenv.sh/containers/)) uses `devenv` from `home.nix` and runs images with rootless podman instead of Docker:

- `podman` and `podman-docker` come from the distro (`packages/arch.txt`). Rootless podman needs the setuid `newuidmap`, which Nix cannot provide on a non-NixOS system. `podman-docker` provides a `docker` command for manual use.
- `home.nix` sets `DOCKER_HOST=unix://$XDG_RUNTIME_DIR/podman/podman.sock`. The `docker run` that `devenv container run` calls (from nixpkgs' `docker-client`) uses it.
- The image copy uses skopeo's `docker-daemon:` transport. That transport ignores `DOCKER_HOST` and always uses `/var/run/docker.sock`, which `podman-docker` links to the rootful socket by default. So `/etc/tmpfiles.d/podman-docker.conf` points `/run/docker.sock` at the user's rootless socket instead.
- `scripts/local-setup.sh --packages-only` installs both, adds subuid/subgid ranges if they are missing, enables the user `podman.socket`, and writes that tmpfiles override. No group or root daemon is needed.

The nix2container inputs are set per project, not here. Run this once in each project:

```sh
devenv inputs add nix2container github:nlewo/nix2container --follows nixpkgs
devenv inputs add mk-shell-bin github:rrbutani/nix-mk-shell-bin
devenv container build shell && devenv container run shell
```

## Remote deploy vs. local setup

| | `scripts/local-setup.sh` | `deploy` |
|---|---|---|
| Target | this machine | a remote host over SSH |
| Does | install system packages, `home-manager switch` | rsync the current project, optionally build/run it there |
| Run from | `~/dotfiles` | the project you want to deploy |
| Docs | this file | [`deploy/README.md`](deploy/README.md) |

`deploy` is installed as a command by the `./deploy` Home Manager module; it never touches the local system.

## Not in this repo

- `~/.zsh/secrets.zsh`: sourced by zsh if it exists; keep tokens and other secrets there.
- `~/.config/dms/`: DMS writes its own settings.
