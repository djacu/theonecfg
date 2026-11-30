inputs:

let

  inherit (inputs.nixpkgs-lib)
    lib
    ;

  inherit (lib.attrsets)
    attrNames
    genAttrs
    ;

  inherit (lib.lists)
    elem
    ;

  inherit (inputs.self.library.path)
    getDirectoryNames
    ;

  inherit (inputs.self.theonecfg)
    knownHosts
    ;

in

genAttrs (getDirectoryNames ./.) (
  host:
  inputs.nixpkgs.lib.nixosSystem {
    modules = [
      (
        { config, ... }:
        {
          assertions = [
            {
              assertion = elem config.networking.hostName (attrNames knownHosts);
              message = "Hostname is not known!";
            }
          ];
          networking.hostName = host;
        }
      )
      inputs.nixpkgs.nixosModules.readOnlyPkgs
      {
        # Every host is x86_64 today. This has to become a per-host value
        # when an aarch64-linux host is added.
        nixpkgs.pkgs = inputs.self.legacyPackages.x86_64-linux;
      }
      inputs.self.nixosModules.default
      ./${host}
    ];

    specialArgs = {
      inherit (inputs.self) theonecfg;
    };
  }
)
