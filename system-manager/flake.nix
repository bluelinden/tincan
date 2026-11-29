{
  description = "system-manager configuration for this image";

  inputs = {
    # system-manager `main` currently requires nixpkgs 26.11 (nixos-unstable
    # has already moved on to 27.05). Bump both together when system-manager
    # updates its supported release.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

    system-manager = {
      url = "github:numtide/system-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-system-graphics = {
      url = "github:soupglasses/nix-system-graphics";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      system-manager,
      nix-system-graphics,
    }:
    {
      # Expose the system-manager CLI pinned by this flake's lockfile so
      # activation always uses the same version the config was built against
      # (instead of `nix run github:numtide/system-manager`, which floats).
      packages.x86_64-linux.system-manager = system-manager.packages.x86_64-linux.default;

      systemConfigs.default = system-manager.lib.makeSystemConfig {
        modules = [
          nix-system-graphics.systemModules.default
          ./system.nix
        ];
      };
    };
}
