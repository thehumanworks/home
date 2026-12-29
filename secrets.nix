{
  config,
  lib,
  pkgs,
  ...
}:
let
  mac = pkgs.stdenv.hostPlatform.isDarwin;
  login = "doppler.local.toml";

  # Provider merging first shipped in 1.52. The Mac needs it to combine its
  # encrypted login with the project and config from each repository.
  macFnox = pkgs.stdenvNoCC.mkDerivation (final: {
    pname = "fnox";
    version = "1.52.0";
    src = pkgs.fetchurl {
      url = "https://github.com/jdx/fnox/releases/download/v${final.version}/fnox-aarch64-apple-darwin.tar.gz";
      hash = "sha256-+Pus8qXpMsKETFYUTKIXSaFa3ZLURQXNG/U65uZ1hw8=";
    };
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    installPhase = ''install -Dm755 fnox "$out/bin/fnox"'';
    meta.mainProgram = "fnox";
  });
in
{
  home.packages = [
    pkgs.doppler
    # Keep existing 1Password references and encrypted .env jobs working.
    pkgs._1password-cli
    pkgs.dotenvx
  ];

  programs.fnox = {
    enable = true;
    package = if mac && lib.versionOlder pkgs.fnox.version "1.52" then macFnox else pkgs.fnox;
    enableFishIntegration = false;
    settings = {
      default_provider = "doppler";
      providers.doppler = {
        type = "doppler";
        merge = lib.mkIf mac true;
      };
      import = lib.mkIf mac [ login ];
      providers.op.type = "1password";
      if_missing = "error";
      env = "exec";
      daemon.enabled = false;

      # Consume provider credentials in fnox and strip them from the child.
      secrets =
        lib.genAttrs
          [
            "DOPPLER_TOKEN"
            "FNOX_DOPPLER_TOKEN"
            "OP_SERVICE_ACCOUNT_TOKEN"
            "FNOX_OP_SERVICE_ACCOUNT_TOKEN"
          ]
          (_: {
            env = false;
            if_missing = "ignore";
          });
    };
  };

  # Imports must exist. Leave an existing login alone and keep its contents
  # outside the Nix store. An empty file uses the normal Doppler CLI login.
  home.activation.fnoxLogin = lib.mkIf mac (
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      loginFile=${lib.escapeShellArg "${config.xdg.configHome}/fnox/${login}"}
      if [[ ! -e "$loginFile" && ! -L "$loginFile" ]]; then
        run ${pkgs.coreutils}/bin/install -m 600 /dev/null "$loginFile"
      fi
    ''
  );
}
