{
  description = "A very basic flake";

  inputs = {
    nixpkgs.url = "https://nixos.org/channels/nixos-26.11/nixexprs.tar.zst";
    nixpkgs-unstable.url = "https://nixos.org/channels/nixos-unstable/nixexprs.tar.zst";

    # libraries

    systems.url = "path:systems.nix";
    systems.flake = false;

    blank.url = "path:blank";
    blank.flake = false;

    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";

    flake-utils.url = "github:numtide/flake-utils";
    flake-utils.inputs.systems.follows = "systems";

    dns.url = "github:kirelagin/dns.nix";
    dns.inputs.nixpkgs.follows = "nixpkgs";
    dns.inputs.flake-utils.follows = "flake-utils";

    import-tree.url = "github:denful/import-tree";

    deploy-rs.url = "github:serokell/deploy-rs?ref=v1.0.0";
    deploy-rs.inputs.nixpkgs.follows = "blank";
    deploy-rs.inputs.flake-compat.follows = "blank";
    deploy-rs.inputs.utils.follows = "flake-utils";

    # flake modules

    devshell.url = "github:numtide/devshell";
    devshell.inputs.nixpkgs.follows = "nixpkgs";

    git-hooks.url = "github:cachix/git-hooks.nix";
    git-hooks.inputs.flake-compat.follows = "blank";
    git-hooks.inputs.nixpkgs.follows = "nixpkgs";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    # nixos modules

    preservation.url = "github:nix-community/preservation";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "blank";

    home-manager.url = "github:nix-community/home-manager?ref=release-26.11";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "blank";

    niks3.url = "github:Mic92/niks3";
    niks3.inputs.nixpkgs.follows = "nixpkgs";

    nix-minecraft.url = "github:Infinidoge/nix-minecraft";
    nix-minecraft.inputs.nixpkgs.follows = "nixpkgs";
    nix-minecraft.inputs.flake-compat.follows = "blank";
    nix-minecraft.inputs.systems.follows = "systems";
  };

  outputs =
    { flake-parts, import-tree, ... }@inputs:
    let
      self-lib = import ./lib { inherit (inputs.nixpkgs) lib; };
      modules = self-lib.listModules ./flake-modules;
      profiles = self-lib.listModules ./flake;
    in
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.git-hooks.flakeModule
        inputs.treefmt-nix.flakeModule
        inputs.home-manager.flakeModules.default
        (import-tree ./modules)
      ]
      ++ self-lib.mkImports modules
      ++ self-lib.mkImports profiles;

      flake.lib = self-lib;
      flake.flakeModules = self-lib.mkModules modules;

      systems = import inputs.systems;
    };
}
