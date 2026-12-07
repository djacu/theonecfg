{
  config,
  lib,
  ...
}:
let

  inherit (lib.attrsets)
    attrValues
    ;

  inherit (lib.lists)
    any
    concatMap
    filter
    unique
    ;

  inherit (lib.modules)
    mkDefault
    mkIf
    mkMerge
    ;

  inherit (lib.options)
    literalExpression
    mkEnableOption
    mkOption
    ;

  inherit (lib.strings)
    hasPrefix
    ;

  inherit (lib.types)
    attrsOf
    listOf
    str
    submodule
    ;

  cfg = config.theonecfg.storage.persistence;

  # The state of a service that nixpkgs or more than one module can turn on,
  # kept when nixpkgs' own flag for it is set.
  whenOn = flag: directories: { directories = mkIf flag (mkDefault directories); };

  named = unique (
    cfg.defaultDirectories ++ concatMap (entry: entry.directories) (attrValues cfg.paths)
  );

  # A directory inside another kept one is kept already. Mounting it too
  # would put a second mount of the same data on top of the first.
  kept = filter (dir: !(any (other: hasPrefix "${other}/" dir) named)) named;

in
{
  options.theonecfg.storage.persistence = {
    enable = mkEnableOption "keeping state on a host whose root file system is emptied at boot";

    root = mkOption {
      type = str;
      default = "/persist";
      description = "Mount point of the file system that holds the kept state.";
    };

    defaultDirectories = mkOption {
      type = listOf str;
      default = [
        "/var/log"
        "/var/lib/nixos"
        "/var/lib/systemd"
        "/var/lib/private"
        "/var/lib/lastlog"
        "/var/spool"
        "/var/tmp"
      ];
      description = ''
        Directories kept on every host that turns this on. The reason for
        each is in docs/investigations/persistence-defaults.md. A definition
        replaces the list; use `paths` to add to it.
      '';
    };

    defaultFiles = mkOption {
      type = listOf str;
      default = [
        "/etc/machine-id"
      ]
      ++ concatMap (key: [
        key.path
        "${key.path}.pub"
      ]) config.services.openssh.hostKeys;
      defaultText = literalExpression ''
        [ "/etc/machine-id" ]
        ++ concatMap (key: [ key.path "''${key.path}.pub" ]) config.services.openssh.hostKeys
      '';
      description = ''
        Files kept on every host that turns this on: the machine ID and the
        SSH host keys, so that the host's fingerprints do not change. A
        definition replaces the list; use `paths` to add to it.
      '';
    };

    paths = mkOption {
      type = attrsOf (submodule {
        options = {
          directories = mkOption {
            type = listOf str;
            default = [ ];
            description = ''
              Directories to keep. One that lies inside another kept
              directory is left out, since it is kept already.
            '';
          };
          files = mkOption {
            type = listOf str;
            default = [ ];
            description = ''
              Files to keep. A file that its program replaces by renaming a
              temporary file over it cannot be kept; keep its directory.
            '';
          };
        };
      });
      default = { };
      example = literalExpression ''
        {
          grafana.directories = [ "/var/lib/grafana" ];
          # This host keeps Loki's data on another file system.
          loki.directories = [ ];
        }
      '';
      description = ''
        More state to keep, under a name for what it belongs to. A module
        that turns a service on names the service's state here with
        `mkDefault`, so that a host can replace the list.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      fileSystems.${cfg.root}.neededForBoot = true;

      environment.persistence.${cfg.root} = {
        hideMounts = true;
        directories = kept;
        files = unique (cfg.defaultFiles ++ concatMap (entry: entry.files) (attrValues cfg.paths));
      };

      theonecfg.storage.persistence.paths = {
        accounts-daemon = whenOn config.services.accounts-daemon.enable [ "/var/lib/AccountsService" ];
        bluetooth = whenOn config.hardware.bluetooth.enable [ "/var/lib/bluetooth" ];
        colord = whenOn config.services.colord.enable [ "/var/lib/colord" ];
        cups = whenOn config.services.printing.enable [ "/var/lib/cups" ];
        fprintd = whenOn config.services.fprintd.enable [ "/var/lib/fprint" ];
        fwupd = whenOn config.services.fwupd.enable [ "/var/lib/fwupd" ];
        logrotate = whenOn config.services.logrotate.enable [ "/var/lib/logrotate" ];
        networkmanager = whenOn config.networking.networkmanager.enable [
          "/var/lib/NetworkManager"
          "/etc/NetworkManager/system-connections"
        ];
        power-profiles-daemon = whenOn config.services.power-profiles-daemon.enable [
          "/var/lib/power-profiles-daemon"
        ];
        upower = whenOn config.services.upower.enable [ "/var/lib/upower" ];
      };
    }

    # logrotate replaces its state file by renaming a temporary file over it,
    # which fails on a kept file. Inside a kept directory it works.
    (mkIf config.services.logrotate.enable {
      services.logrotate.extraArgs = [
        "--state"
        "/var/lib/logrotate/status"
      ];
    })
  ]);
}
