{
  config,
  pkgs,
  lib,
  ...
}:
let
  omz = "${pkgs.oh-my-zsh}/share/oh-my-zsh";
  dotfiles = "${config.home.homeDirectory}/dotfiles";

  alacritty-x11 = pkgs.writeShellScriptBin "alacritty" ''
    unset WAYLAND_DISPLAY
    exec /usr/bin/alacritty "$@"
  '';
in
{
  imports = [
    ./claude.nix
    ./deploy
  ];
  home.stateVersion = "26.05";

  home.file.".xprofile".text = ''
    # export GTK_IM_MODULE=fcitx
    # export QT_IM_MODULE=fcitx
    export XMODIFIERS=@im=fcitx
    # export SDL_IM_MODULE=fcitx
  '';

  targets.genericLinux.enable = true;

  home.sessionVariables = {
    EDITOR = "nvim";
    # docker clients (devenv container, skopeo docker-daemon:) talk to rootless podman
    DOCKER_HOST = "unix://$XDG_RUNTIME_DIR/podman/podman.sock";
  };

  home.sessionPath = [
    "$HOME/.local/bin"
    "$HOME/go/bin"
  ];

  fonts.fontconfig.enable = true;

  nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (pkgs.lib.getName pkg) [ "claude-code" ];

  home.packages = with pkgs; [
    alacritty-x11
    nerd-fonts.jetbrains-mono
    noto-fonts
    noto-fonts-cjk-sans

    xclip
    ripgrep
    fd
    jq
    lsd
    unzip
    p7zip
    wget
    tldr
    devenv

    nodejs_22
    pnpm
    go
    rustup

    # network
    mosh
    netcat-openbsd
    dnsutils # dig, nslookup
    nmap
    socat
    mtr
    traceroute
    whois
    iftop

    # debug / system observation
    lsof
    strace
    gdb
    htop
    ncdu
    tree
    psmisc # killall, pstree
    rsync
    zip
  ];

  # keyboard-driven PDF viewer
  # 預設鍵位：p 建 portal、<Tab> 跳 portal、l 預覽引用、F smart jump、
  #           <Backspace> 返回、<F12> 開第二視窗顯示 portal 目標
  programs.sioyek = {
    enable = true;

    config = {
      # 外觀
      "startup_commands" = [ "toggle_custom_color" ];
      "custom_background_color" = "0.12 0.12 0.15";
      "custom_text_color" = "0.85 0.85 0.85";
      "page_separator_width" = "4";
      "page_separator_color" = "0.2 0.2 0.2";
      "ui_font" = "JetBrainsMono Nerd Font";
      "font_size" = "16";
      "status_bar_font_size" = "14";

      # 行為
      "should_launch_new_window" = "1";
      "super_fast_search" = "1";
      "sort_bookmarks_by_location" = "1";
      "check_for_updates_on_startup" = "0";
      "zoom_inc_factor" = "1.1";

      # 視窗大小（niri 對 sioyek 設 default-column-width {}，由這裡決定寬度）
      # 1920 寬、gaps 16 下約等於 0.65 / 0.35 的 column 比例
      "single_main_window_size" = "1222 1006";
      "main_window_size" = "1222 1006";
      "helper_window_size" = "650 1006";

      # 閱讀輔助
      "visual_mark_color" = "0.3 0.3 0.3 0.15";
      "overview_size" = "0.6 0.5";
      "rerender_overview" = "1";
    };

    bindings = {
      "screen_down" = "<C-d>";
      "screen_up" = "<C-u>";
      "toggle_custom_color" = "<f8>";
      # fcitx5 下 `/' 會被吞掉，改用 gt + 符號跳 mark（如 gtt 跳到 mark t）
      "goto_mark" = "gt";
    };
  };

  xdg.configFile."fontconfig/conf.d/60-symbols-fallback.conf".text = ''
    <?xml version="1.0"?>
    <!DOCTYPE fontconfig SYSTEM "fonts.dtd">
    <fontconfig>
      <alias>
        <family>JetBrainsMono Nerd Font Mono</family>
        <prefer>
          <family>JetBrainsMono Nerd Font Mono</family>
          <family>Noto Sans Mono CJK TC</family>
          <family>Noto Sans Symbols 2</family>
        </prefer>
      </alias>
    </fontconfig>
  '';

  xdg.dataFile."applications/Alacritty.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=Alacritty
    GenericName=Terminal
    Comment=A fast, cross-platform, OpenGL terminal emulator
    Exec=env -u WAYLAND_DISPLAY /usr/bin/alacritty
    Icon=Alacritty
    Terminal=false
    Categories=System;TerminalEmulator;
    StartupWMClass=Alacritty
  '';

  programs.alacritty = {
    enable = true;
    package = null;

    settings = {
      window = {
        padding = {
          x = 6;
          y = 6;
        };
        dynamic_padding = true;
      };

      font = {
        size = 14;
        normal.family = "JetBrainsMono Nerd Font Mono";
      };

      terminal.shell = {
        program = "${pkgs.zsh}/bin/zsh";
        args = [ "-l" ];
      };
    };
  };

  # kitty comes from nixpkgs; it finds the GPU through targets.genericLinux.gpu
  # (run `sudo non-nixos-gpu-setup` once). Settings mirror alacritty above.
  programs.kitty = {
    enable = true;

    font = {
      name = "JetBrainsMono Nerd Font Mono";
      size = 14;
    };

    settings = {
      # alacritty padding is in px, kitty's in pt: 4.5pt ≈ 6px at 96 dpi.
      window_padding_width = "4.5";
      # Like alacritty's dynamic_padding: spread leftover space evenly.
      placement_strategy = "center";
      shell = "${pkgs.zsh}/bin/zsh -l";
    };
  };

  programs.git = {
    enable = true;
    # Global gitignore (~/.config/git/ignore). fd/rg honor it too, so fzf-lua's
    # file picker skips these tool-generated hidden dirs in every repo.
    ignores = [
      ".cache/"
      ".direnv/"
      ".devenv/"
      "__pycache__/"
      ".mypy_cache/"
      ".pytest_cache/"
      ".ruff_cache/"
      ".ccls-cache/"
    ];
    settings = {
      # user.email is set per account in flake.nix
      user.name = "kuangtatang";
      init.defaultBranch = "main";
    };
  };

  programs.delta = {
    enable = true;
    enableGitIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = false;
  };
  programs.zoxide.enable = true;
  programs.bat.enable = true;
  programs.lazygit.enable = true;
  programs.btop.enable = true;
  programs.starship = {
    enable = true;
    enableZshIntegration = false;
    # Generated once with `starship preset bracketed-segments -o starship.toml`;
    # vendored to avoid import-from-derivation.
    settings = fromTOML (builtins.readFile ./starship.toml);
  };

  # Persistent shells without a multiplexer: `shpool attach <name>` (locally
  # or over `mosh host -- shpool attach <name>`), detach with Ctrl-Space Ctrl-q (default).
  # The daemon is socket-activated by the systemd user units below.
  services.shpool = {
    enable = true;
    settings = {
      motd = "never";
      # starship owns the prompt; don't let shpool prepend to PS1.
      prompt_prefix = "";
    };
  };

  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.nh = {
    enable = true;
    flake = "${config.home.homeDirectory}/dotfiles";
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep-since 7d --keep 5";
    };
  };

  # Only writes ~/.config/nix/nix.conf; nix itself comes from the system
  # install (the package is used to validate the generated file).
  nix = {
    package = pkgs.nix;
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      warn-dirty = false;
    };
  };

  programs.neovim = {
    enable = true;
    viAlias = true;
    vimAlias = true;
    sideloadInitLua = true;
    extraPackages = with pkgs; [
      # LSP
      bash-language-server
      clang-tools
      lua-language-server
      gopls
      nixd
      pyright
      ruff
      typescript-language-server
      typescript
      vscode-langservers-extracted
      yaml-language-server

      # conform.nvim
      stylua
      shfmt
      nixfmt

      # treesitter
      gcc
      tree-sitter

    ];
  };

  xdg.configFile."nvim".source = config.lib.file.mkOutOfStoreSymlink "${dotfiles}/nvim";

  # niri itself is a system package (packages/arch.txt); only its config lives here.
  # Out-of-store link like nvim: editing niri/config.kdl in the repo is picked up by
  # niri's live reload without a switch. Only this file is linked, so
  # ~/.config/niri/dms/ stays a normal writable directory.
  xdg.configFile."niri/config.kdl".source =
    config.lib.file.mkOutOfStoreSymlink "${dotfiles}/niri/config.kdl";

  programs.zsh = {
    enable = true;
    enableCompletion = true;

    # Load order (initContent mkOrder): compinit 570 -> our plugin block 600
    # (zsh-vi-mode, oh-my-zsh bits, fzf-tab) -> autosuggestions 700 ->
    # syntax-highlighting 1200 -> history-substring-search 1250.
    # fzf-tab must load after compinit but before widget-wrapping plugins.
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
    historySubstringSearch = {
      enable = true;
      # Bound in zvm_after_init instead: zsh-vi-mode resets keymaps on init.
      searchUpKey = [ ];
      searchDownKey = [ ];
    };

    history = {
      size = 50000;
      save = 50000;
      share = true;
      # ignoreSpace is on by default: commands starting with a space are not saved.
      ignoreAllDups = true;
      expireDuplicatesFirst = true;
      extended = true; # record timestamps and durations
    };

    shellAliases = {
      ls = "lsd";
    };

    initContent = lib.mkMerge [
      (lib.mkOrder 600 ''
          setopt interactive_comments

          [[ -f ~/.zsh/secrets.zsh ]] && source ~/.zsh/secrets.zsh

          # devenv's clap-generated _devenv only defines its real completer and
          # re-runs compdef when autoloaded, so the first Tab completes nothing.
          # Run it once now so the real completer is bound from the start.
          if (( $+functions[compdef] )) && autoload +X _devenv 2>/dev/null; then
            _devenv
          fi

          ZVM_VI_SURROUND_BINDKEY=s-prefix

          function zvm_vi_yank_to_clipboard(){
            zle vi-yank
            local data
            data=$(printf '%s' "$CUTBUFFER")
            case "$(uname -s)" in
              Darwin)
          command -v pbcopy >/dev/null 2>&1 && printf '%s' "$data" | pbcopy
          ;;
        Linux)
          if command -v wl-copy >/dev/null 2>&1; then
             printf '%s' "$data" | wl-copy
          elif command -v xclip >/dev/null 2>&1; then
             printf '%s' "$data" | xclip -selection clipboard
          elif command -v clip.exe >/dev/null 2>&1; then
             printf '%s' "$data" | clip.exe
          fi
          ;;
            esac
          }
          zle -N zvm_vi_yank_to_clipboard

          function zvm_after_init() {
            zmodload zsh/terminfo
            [[ -n "$terminfo[kcuu1]" ]] && bindkey -M viins "$terminfo[kcuu1]" history-substring-search-up
            [[ -n "$terminfo[kcud1]" ]] && bindkey -M viins "$terminfo[kcud1]" history-substring-search-down
            bindkey -M viins '^[[A' history-substring-search-up
            bindkey -M viins '^[[B' history-substring-search-down
            bindkey -M viins '^R' history-incremental-search-backward
            bindkey -M viins '^F' history-incremental-search-forward
          }

          function zvm_after_lazy_keybindings(){
           bindkey -M vicmd 'k' history-substring-search-up
           bindkey -M vicmd 'j' history-substring-search-down
           bindkey -M vicmd '/' history-incremental-search-forward
           bindkey -M vicmd '?' history-incremental-search-backward
           bindkey -M vicmd 'y' zvm_vi_yank_to_clipboard
           bindkey -M visual 'y' zvm_vi_yank_to_clipboard
          }

          source ${pkgs.zsh-vi-mode}/share/zsh-vi-mode/zsh-vi-mode.plugin.zsh

          source ${omz}/lib/git.zsh
          source ${omz}/lib/clipboard.zsh
          source ${omz}/plugins/git/git.plugin.zsh
          source ${omz}/plugins/extract/extract.plugin.zsh
          source ${omz}/plugins/colored-man-pages/colored-man-pages.plugin.zsh
          source ${omz}/plugins/copypath/copypath.plugin.zsh
          source ${omz}/plugins/copyfile/copyfile.plugin.zsh
          source ${omz}/plugins/command-not-found/command-not-found.plugin.zsh

          source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh
      '')

      (lib.mkAfter ''
        eval "$(starship init zsh)"

        autoload -Uz add-zsh-hook
        _osc133_precmd() { local s=$?; print -n "\e]133;D;$s\a\e]133;A\a"; }
        _osc133_preexec() { print -n "\e]133;C\a"; }
        add-zsh-hook precmd _osc133_precmd
        add-zsh-hook preexec _osc133_preexec
        PS1+=$'%{\e]133;B\a%}'
      '')
    ];
  };

  programs.home-manager.enable = true;
}
