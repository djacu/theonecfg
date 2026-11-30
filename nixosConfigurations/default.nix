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
  inputs.nixpkgs-unstable.lib.nixosSystem {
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
      inputs.self.nixosModules.default
      ./${host}
    ];

    specialArgs = {
      inherit (inputs.self) theonecfg;
    };
  }
)
