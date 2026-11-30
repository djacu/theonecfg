inputs:
let

  inherit (inputs.nixpkgs-lib)
    lib
    ;

  inherit (lib.attrsets)
    genAttrs'
    mergeAttrsList
    ;

  inherit (lib.lists)
    map
    ;

  inherit (lib.modules)
    mkForce
    ;

  inherit (lib.trivial)
    pipe
    ;

  inherit (inputs.self.library.path)
    getDirectoryNames
    ;

  # Every home is x86_64 today. This has to become a per-host value when an
  # aarch64-linux host is added.
  pkgs = inputs.self.legacyPackages.x86_64-linux;

  mkUsersForHost =
    host:
    genAttrs' (getDirectoryNames ./${host}) (user: {
      name = host + "-" + user;
      value = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          inputs.self.homeModules.${user}
          # Standalone home-manager would otherwise import nixpkgs again from
          # pkgs.path.
          { _module.args.pkgs = mkForce pkgs; }
          ./${host}/${user}
        ];
        extraSpecialArgs = {
          inherit (inputs.self) theonecfg;
        };
      };
    });

in

pipe ./. [
  getDirectoryNames
  (map mkUsersForHost)
  mergeAttrsList
]
