{
  config,
  lib,
  pkgs,
  ...
}:
let

  inherit (lib.modules)
    mkIf
    ;

  cfg = config.theonecfg.users.djacu;

in
{
  config = mkIf (cfg.enable && config.theonecfg.programs.noctalia.enable) {

    # The shell also sends this picture to AccountsService, where the greeter
    # reads it. That needs the patch in overlays/fixes/noctalia.
    programs.noctalia.settings.shell.avatar_path =
      "${pkgs.theonecfg-avatars}/share/pixmaps/faces/theonecfg/djacu.png";

  };
}
