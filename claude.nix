# Claude Code via home-manager's programs.claude-code module.
#
# Import from your home.nix:   imports = [ ./claude.nix ];
# Needs `inputs` passed in, e.g. in flake.nix:
#   homeConfigurations.<you> = home-manager.lib.homeManagerConfiguration {
#     extraSpecialArgs = { inherit inputs; };
#     ...
#   };
#
# Expected layout next to this file:
#   claude/skills/gen-git-commit-msg/SKILL.md
#   claude/skills/tuios-tml/SKILL.md
{
  config,
  pkgs,
  inputs,
  ...
}:

let
  system = pkgs.stdenv.hostPlatform.system;

  # Verify output names with:
  #   nix flake show github:dmtrKovalenko/fff.nvim
  # tuios itself (used by the tuios-tml skill) is installed in home.nix.
  fff-mcp = inputs.fff.packages.${system}.fff-mcp;
in
{
  programs.claude-code = {
    enable = true;
    package = pkgs.claude-code;

    # Keep ~/.claude/settings.json writable. On each switch the values below
    # are merged in; everything else in the file (including what Claude Code
    # writes itself) is preserved.
    #
    # Caveat: a declared array REPLACES the existing one. So `permissions.ask`
    # is declared here, but `permissions.allow` is deliberately NOT, because
    # Claude Code adds to it when you pick "don't ask again".
    mutableSettings = true;

    settings = {
      # No Co-Authored-By / "Generated with Claude Code" on commits and PRs.
      # Newer Claude Code versions may use `attribution` instead; check /config.
      includeCoAuthoredBy = false;

      permissions.ask = [ "Bash(git commit:*)" ];

      # Show Claude Code's alerts as desktop popups (DMS is the notification
      # server on niri), since the terminal bell is easy to miss without
      # headphones. Notification = needs input / permission; Stop = turn done.
      hooks =
        let
          notify = urgency: fallback: {
            hooks = [
              {
                type = "command";
                command = ''
                  ${pkgs.jq}/bin/jq -r '"\(.cwd | split("/") | last)\t\(.message // "${fallback}")"' \
                    | { IFS=$'\t' read -r dir msg; notify-send -a "Claude Code" -u ${urgency} "Claude Code · $dir" "$msg"; }
                '';
              }
            ];
          };
        in
        {
          Notification = [ (notify "critical" "需要你的回應") ];
          Stop = [ (notify "normal" "已完成") ];
        };
    };

    # Attribute-set form: each skill gets its own entry, so ~/.claude/skills
    # itself stays a normal directory and `tuios integration install` can
    # still add its skill there. (A plain path here would make the whole
    # skills directory a read-only link.)
    skills = {
      gen-git-commit-msg = ./claude/skills/gen-git-commit-msg;
      tuios-tml = ./claude/skills/tuios-tml;
    };

    mcpServers = {
      fff = {
        type = "stdio";
        command = "${fff-mcp}/bin/fff-mcp";
      };
    };

    # Optional: global ~/.claude/CLAUDE.md, managed (read-only) by home-manager.
    # Only enable if you don't already keep a hand-edited ~/.claude/CLAUDE.md.
    # context = ''
    #   For any file search or grep in the current git-indexed directory, use fff tools.
    # '';
    rules = {
      fff = ''
        For any file search or grep in the current git-indexed directory, use fff tools.
      '';
      tuios = ''
        If $TUIOS_ENV is 1 and the task will produce test results, timings, counts or a comparison, invoke the tuios-tml skill before you start the task.
      '';
    };
  };
}
