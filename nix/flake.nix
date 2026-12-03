{
  description = "Home Manager profiles for minerva, freya, and minimal VPS setup";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-25.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    app-manager = {
      url = "github:kem-a/AppManager";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-25.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = inputs@{ nixpkgs, home-manager, sops-nix, ... }:
    let
      system = "x86_64-linux";
      mkHome = import ./lib/mkHome.nix {
        inherit home-manager nixpkgs system;
        extraModules = [
          sops-nix.homeManagerModules.sops
          inputs.nix-index-database.homeModules.default
          ({ ... }: {
            programs.nix-index-database.comma.enable = true;
          })
        ];
        extraSpecialArgs = { inherit inputs; };
      };
      pkgsUnstable = inputs.nixpkgs-unstable.legacyPackages.${system};
    in {
      devShells.${system}.quickshell = pkgsUnstable.mkShell {
        packages = with pkgsUnstable; [
          (import ./home/files/illogical-impulse/package.nix { pkgs = pkgsUnstable; inherit pkgsUnstable; })
          quickshell
          sway
          grim
        ];
      };

      homeConfigurations = {
        minerva = mkHome {
          username = "veirt";
          homeDirectory = "/home/veirt";
          modules = [ ./home/hosts/minerva.nix ];
        };

        freya = mkHome {
          username = "veirt";
          homeDirectory = "/home/veirt";
          modules = [ ./home/hosts/freya.nix ];
        };

        minimal = mkHome {
          username = "veirt";
          homeDirectory = "/home/veirt";
          modules = [ ./home/profiles/minimal.nix ];
        };
      };
    };
}
