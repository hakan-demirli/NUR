{
  description = "A collection of small applications";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    flake-utils.url = "github:numtide/flake-utils";
    gufo = {
      url = "github:gufo-org/gufo";
      inputs.nixpkgs.follows = "nixpkgs";
    };

  };

  outputs =
    {
      nixpkgs,
      flake-utils,
      ...
    }@inputs:
    let
      inherit (nixpkgs) lib;
      findPackageDirs =
        fpath:
        lib.filterAttrs (
          name: type: type == "directory" && builtins.pathExists (fpath + "/${name}/default.nix")
        ) (builtins.readDir fpath);
      allPackageNames = lib.attrNames (findPackageDirs ./pkgs);

      perSystem =
        flake-utils.lib.eachSystem
          (lib.filter (s: !(lib.hasInfix "darwin" s)) flake-utils.lib.defaultSystems)
          (
            system:
            let
              pkgs = import nixpkgs {
                inherit system;
                config.allowUnfree = true;
              };

              allMyPackages = lib.genAttrs allPackageNames (
                name: pkgs.callPackage (./pkgs + "/${name}/default.nix") { }
              );

              validPackages = lib.filterAttrs (
                _name: pkg: !(pkg.meta.broken or false) && lib.meta.availableOn pkgs.stdenv.hostPlatform pkg
              ) allMyPackages;
            in
            {
              packages =
                validPackages
                // {
                  default = pkgs.buildEnv {
                    name = "small-apps-bundle-${system}";
                    paths = lib.attrValues validPackages;
                    meta.description = "Build environment containing all enabled small-apps";
                  };
                }
                // lib.optionalAttrs (system == "x86_64-linux") {
                  gufo = inputs.gufo.packages.x86_64-linux.default;
                };

              formatter = import ./nix/formatters.nix { inherit pkgs; };
            }
            // lib.optionalAttrs (system == "x86_64-linux") {
              checks =
                import ./nix/checks.nix { inherit pkgs; }
                // lib.concatMapAttrs (
                  name: _:
                  lib.optionalAttrs (builtins.pathExists (./pkgs + "/${name}/nix/checks.nix")) (
                    lib.mapAttrs' (check: lib.nameValuePair "${name}-${check}") (
                      import (./pkgs + "/${name}/nix/checks.nix") { inherit pkgs; }
                    )
                  )
                ) (findPackageDirs ./pkgs);
            }
          );

    in
    perSystem
    // {
      overlays.default =
        final: _:
        lib.genAttrs allPackageNames (name: final.callPackage (./pkgs + "/${name}/default.nix") { })
        // lib.optionalAttrs (final.stdenv.hostPlatform.system == "x86_64-linux") {
          gufo = inputs.gufo.packages.x86_64-linux.default;
        };
    };
}
