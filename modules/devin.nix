# Devin CLI, from the same bundle as https://cli.devin.ai/install.sh.
# nixpkgs' devin-cli lags behind and leaves out the libexec helpers (Computer Use).
{ lib, pkgs, ... }:
let
  inherit (pkgs.stdenv.hostPlatform) system isLinux;
  # `rebuild` refreshes the pin before evaluation. Direct Nix builds use it as-is.
  inherit (builtins.fromJSON (builtins.readFile ./devin-release.json)) version targets;
  release = targets.${system} or (throw "devin: no release binary for ${system}");

  devin = pkgs.stdenvNoCC.mkDerivation {
    pname = "devin-cli";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://static.devin.ai/cli/${version}/devin-${version}-${release.target}.tar.gz";
      inherit (release) hash;
    };

    # The Linux CLI is static, but its Computer Use helper needs glibc.
    nativeBuildInputs = lib.optional isLinux pkgs.autoPatchelfHook;
    dontUnpack = true;
    dontBuild = true;
    dontStrip = true;
    dontFixup = !isLinux; # Preserve upstream macOS signatures.
    # No `distribution` marker, unlike install.sh: without one, `devin update` just
    # says auto-update is unavailable. The other markers point to brew, npm or apt.
    installPhase = ''
      mkdir -p "$out"
      tar -xzf "$src" -C "$out"
    '';
    meta.mainProgram = "devin";
  };
in
{
  home.packages = [ devin ];
}
