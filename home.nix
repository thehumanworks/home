{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./agents.nix
    ./fish.nix
    ./git.nix
    ./neovim.nix
    ./secrets.nix
  ];

  home = {
    username = "tomas";
    homeDirectory =
      (if pkgs.stdenv.hostPlatform.isDarwin then "/Users/" else "/home/") + config.home.username;
    stateVersion = "26.11";
    packages = with pkgs; [
      fd
      fzf
      jq
      ripgrep
    ];
    sessionPath = [
      "$HOME/.local/bin"
      "$HOME/.nix-profile/bin"
      "/nix/var/nix/profiles/default/bin"
    ];
    shell.enableBashIntegration = false;
    shell.enableZshIntegration = false;
  };

  programs.home-manager.enable = true;

  # Existing repositories use "use flake" in .envrc. Only Fish runs this hook.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  # This Mac mini hosts remote Rex sessions and would otherwise sleep after one minute.
  launchd.agents.caffeinate = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    enable = true;
    config = {
      ProgramArguments = [
        "/usr/bin/caffeinate"
        "-is"
      ];
      KeepAlive = true;
    };
  };
}
