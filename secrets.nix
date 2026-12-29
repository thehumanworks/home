{ pkgs, ... }:
{
  home.packages = [ pkgs._1password-cli ];
  programs.fnox = {
    enable = true;
    enableFishIntegration = false;
    settings = {
      providers.op.type = "1password";
      env = "exec";
      daemon.enabled = false;
      # Consume a headless login in fnox, never pass it to the tool being run.
      secrets.FNOX_OP_SERVICE_ACCOUNT_TOKEN = {
        env = false;
        if_missing = "ignore";
      };
      secrets.OP_SERVICE_ACCOUNT_TOKEN = {
        env = false;
        if_missing = "ignore";
      };
    };
  };
}
