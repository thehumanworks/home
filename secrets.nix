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
    enableFishIntegration = true;
    settings = {
      default_provider = "doppler";
      providers.doppler = {
        type = "doppler";
        merge = lib.mkIf mac true;
      };
      import = lib.mkIf mac [ login ];
      if_missing = "error";
      env = "exec";
      daemon.enabled = false;
    };
  };
}
