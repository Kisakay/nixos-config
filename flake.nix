{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    qxchat-src = {
      url = "git+https://github.com/lqxp/app.git?ref=main&submodules=1";
      flake = false;
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=latest";

    github-redesktop = {
      url = "github:Kisakay/GithubReDesktop";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    cosmic-advanced-player = {
      url = "github:Kisakay/CosmicAdvancedPlayer";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    discord-phoenix = {
      url = "github:efetutorial/discord-phoenix-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Launcher SurviePote (flake du dossier launcher/ du dépôt mc), clone superficiel.
    surviepote = {
      url = "git+https://git.v.bzh/k/mc?dir=launcher&shallow=1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { nixpkgs, nix-flatpak, ... }@inputs:
    let
      system = "x86_64-linux";
      secrets = import /etc/nixos/secrets.nix;
    in
    {
      nixosConfigurations."fw12" = nixpkgs.lib.nixosSystem {
        inherit system;
        specialArgs = { inherit inputs secrets; };
        modules = [
          ./hosts/framework-laptop-12
          nix-flatpak.nixosModules.nix-flatpak
          inputs.github-redesktop.nixosModules.default
          inputs.cosmic-advanced-player.nixosModules.default
          inputs.surviepote.nixosModules.default
        ];
      };
    };
}
