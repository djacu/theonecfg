{
  config,
  lib,
  ...
}:
let

  inherit (builtins)
    baseNameOf
    ;

  inherit (lib.modules)
    mkIf
    ;

  inherit (lib.options)
    mkEnableOption
    ;

  cfg = config.theonecfg.users.djacu;
in
{
  options.theonecfg.users.djacu.enable = mkEnableOption "djacu user config";

  config = mkIf cfg.enable {

    home.username = baseNameOf ./.;
    home.homeDirectory = "/home/${config.home.username}";

    programs.home-manager.enable = true;

  };
}
