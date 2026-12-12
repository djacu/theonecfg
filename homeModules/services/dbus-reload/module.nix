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

  inherit (lib.options)
    mkEnableOption
    ;

  cfg = config.theonecfg.services.dbus-reload;

in
{

  options.theonecfg.services.dbus-reload.enable =
    mkEnableOption "reloading the session message bus after a home switch";

  config = mkIf cfg.enable {

    # The session bus reads its service files at login. A program that is
    # started through the bus, as Loupe is, and that a switch has just
    # installed is unknown to the bus until it reloads: opening a file with
    # it fails with "name is not activatable". NixOS reloads this bus, and
    # never restarts it, when the system's own bus configuration changes.
    home.activation.reloadSessionBus = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      if [[ -S "''${XDG_RUNTIME_DIR:-/run/user/$UID}/bus" ]]; then
        run ${pkgs.systemd}/bin/busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig || true
      fi
    '';

  };

}
