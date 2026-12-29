{
  description = "Tomas's standalone Home Manager environment";

  nixConfig = {
    extra-substituters = [ "https://cache.numtide.com" ];
    extra-trusted-public-keys = [ "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g=" ];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Numtide builds its cache against its own nixpkgs revision.
    llm-agents.url = "github:numtide/llm-agents.nix";
  };

  outputs =
    {
      nixpkgs,
      home-manager,
      llm-agents,
      ...
    }:
    let
      home =
        system:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            inherit system;
            config.allowUnfreePredicate = pkg: nixpkgs.lib.getName pkg == "1password-cli";
          };
          extraSpecialArgs.agents = llm-agents.packages.${system};
          modules = [ ./home.nix ];
        };
    in
    {
      templates = import ./templates;

      homeConfigurations = {
        tomas = home "aarch64-darwin";
        "tomas@x86_64-linux" = home "x86_64-linux";
        "tomas@aarch64-linux" = home "aarch64-linux";
      };
    };
}
