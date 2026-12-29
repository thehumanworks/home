{ lib, pkgs, ... }:
{
  programs = {
    git = {
      enable = true;
      settings = {
        user.name = "Tomas Roda";
        user.email = "rodat.dev@proton.me";
        init.defaultBranch = "main";
        push.autoSetupRemote = true;
        push.followTags = true;
        pull.rebase = true;
        fetch.prune = true;
        fetch.pruneTags = true;
        merge.conflictStyle = "zdiff3";
        rebase = {
          autoStash = true;
          autoSquash = true;
          updateRefs = true;
        };
        rerere.enabled = true;
        diff.algorithm = "histogram";
        diff.colorMoved = "default";
        branch.sort = "-committerdate";
        tag.sort = "version:refname";
        column.ui = "auto";
        commit.verbose = true;
        help.autocorrect = "prompt";

        # The actual public key and signing policy belong in ~/.gitconfig on each machine.
        gpg.format = "ssh";
        gpg.ssh.program = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin "/Applications/1Password.app/Contents/MacOS/op-ssh-sign";
      };
    };
    gh = {
      enable = true;
      settings.git_protocol = "https";
    };
    delta = {
      enable = true;
      enableGitIntegration = true;
    };
  };
}
