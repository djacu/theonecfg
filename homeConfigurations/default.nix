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

  inherit (lib.trivial)
    pipe
    ;

  inherit (inputs.self.library.path)
    getDirectoryNames
    ;

  mkUsersForHost =
    host:
    genAttrs' (getDirectoryNames ./${host}) (user: {
      name = host + "-" + user;
      value = inputs.home-manager-unstable.lib.homeManagerConfiguration {
        pkgs = import inputs.nixpkgs-unstable {
          # Every home is x86_64 today. This has to become a per-host value
          # when an aarch64-linux host is added.
          system = "x86_64-linux";
          overlays = [ inputs.self.overlays.default ];
        };
        modules = [
          inputs.self.homeModules.${user}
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
