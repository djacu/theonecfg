inputs:
let

  # inherits

  inherit (inputs.nixpkgs-lib)
    lib
    ;

  inherit (lib.attrsets)
    attrValues
    genAttrs
    recurseIntoAttrs
    ;

  inherit (lib.filesystem)
    listFilesRecursive
    packagesFromDirectoryRecursive
    ;

  inherit (lib.fixedPoints)
    composeManyExtensions
    ;

  inherit (lib.lists)
    filter
    optionals
    ;

  inherit (inputs.self.library.path)
    getDirectoryNames
    ;

  # overlays

  # Fixes for upstream nixpkgs packages: every overlay.nix under ./fixes. The
  # directory only exists while at least one fix is pending.
  fixes = composeManyExtensions (
    optionals (builtins.pathExists ./fixes) (
      map import (filter (path: baseNameOf path == "overlay.nix") (listFilesRecursive ./fixes))
    )
  );

  # One overlay per flake input that ships packages; each file takes `inputs`.
  inputOverlays = genAttrs (getDirectoryNames ./inputOverlays) (
    dir: import ./inputOverlays/${dir}/overlay.nix inputs
  );

  # VM tests, nested like nixpkgs' nixosTests.
  nixosTests =
    final: _prev:
    let
      # Wraps testers.runNixOSTest so that a test file supplies only its own
      # module (name, nodes, testScript). Every node gets the flake's NixOS
      # modules and the theonecfg registry, so a test enables options and
      # never imports a module by path.
      runTheonecfgNixOSTest =
        testModule:
        final.testers.runNixOSTest {
          imports = [ testModule ];
          defaults.imports = [ inputs.self.nixosModules.default ];
          node.specialArgs = {
            inherit (inputs.self) theonecfg;
          };
        };
    in
    {
      theonecfgNixosTests = recurseIntoAttrs (packagesFromDirectoryRecursive {
        # newScope only builds the callPackage that carries the wrapper. It
        # is not passed on, so the result stays a plain attribute set.
        callPackage = final.newScope { inherit runTheonecfgNixOSTest; };
        directory = ./nixosTests;
      });
    };

  # No newScope: with it the root directory becomes a scope whose bookkeeping
  # attributes leak into pkgs.
  topLevel =
    final: _prev:
    packagesFromDirectoryRecursive {
      inherit (final) callPackage;
      directory = ./topLevel;
    };

in
inputOverlays
// {

  inherit
    fixes
    nixosTests
    topLevel
    ;

  default = composeManyExtensions (
    [
      fixes
      inputs.nur.overlays.default
      topLevel
      nixosTests
    ]
    ++ (attrValues inputOverlays)
  );

}
