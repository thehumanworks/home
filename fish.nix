{
  config,
  lib,
  pkgs,
  ...
}:
let
  # Login shells can rebuild PATH even when they inherit Home Manager's session.
  sessionPath = lib.concatStringsSep ":" config.home.sessionPath;

  # Preserve $SHELL for agents. A terminal running an explicit -c command is still automation.
  startFish = ''
    if [[ $- == *i* && -t 0 && -t 1 && $TERM != dumb &&
          -z ''${ZSH_EXECUTION_STRING+x} && -z ''${BASH_EXECUTION_STRING+x} &&
          -z ''${IN_NIX_SHELL-} ]]; then
      exec ${lib.getExe pkgs.fish}
    fi
  '';
in
{
  programs = {
    zsh = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
      enable = true;
      package = null;
      enableCompletion = false;
      profileExtra = ''
        typeset -U PATH path
        export PATH="${sessionPath}:$PATH"
      '';
      initContent = lib.mkBefore startFish;
    };

    bash = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
      enable = true;
      package = null;
      enableCompletion = false;
      profileExtra = ''
        case ":$PATH:" in
          *:"$HOME/.nix-profile/bin":*) ;;
          *) export PATH="${sessionPath}:$PATH" ;;
        esac
      '';
      bashrcExtra = ''
        . "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh"
      '';
      initExtra = startFish;
    };

    zoxide.enable = true;
    fish = {
      enable = true;
      interactiveShellInit = ''
        set -g fish_greeting
        set -g fish_color_command 89b4fa
        set -g fish_color_param cdd6f4
        set -g fish_color_quote a6e3a1
        set -g fish_color_error f38ba8
        set -g fish_color_autosuggestion 7f849c
        set -g __fish_git_prompt_showdirtystate 1
      '';
      functions.fish_prompt = ''
        set -l last_status $status
        set_color 89b4fa
        printf '%s' (prompt_pwd)
        set_color cba6f7
        fish_git_prompt ' (%s)'
        set_color normal
        if test $last_status -ne 0
            set_color f38ba8
            printf ' %s' $last_status
            set_color normal
        end
        printf ' > '
      '';
      shellAbbrs = {
        gs = "git status";
        gd = "git diff";
        ga = "git add -A";
        gc = "git commit -m";
        gp = "git push";
      };
    };
  };
}
