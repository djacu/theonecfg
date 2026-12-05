{
  config,
  lib,
  ...
}:
let

  inherit (lib.modules)
    mkIf
    mkMerge
    ;

  inherit (lib.options)
    literalExpression
    mkEnableOption
    mkOption
    ;

  inherit (lib.types)
    str
    ;

  cfg = config.theonecfg.storage.zfs-root;

in
{
  options.theonecfg.storage.zfs-root = {
    enable = mkEnableOption "ZFS support for a host whose root is on ZFS";

    rollback = {
      enable = mkEnableOption "rolling the root dataset back to a snapshot at every boot";

      pool = mkOption {
        type = str;
        example = "zroot";
        description = "Name of the root pool.";
      };

      datasetPath = mkOption {
        type = str;
        default = "local/root";
        description = "Path of the root dataset below the pool.";
      };

      dataset = mkOption {
        type = str;
        default = "${cfg.rollback.pool}/${cfg.rollback.datasetPath}";
        defaultText = literalExpression ''"''${cfg.rollback.pool}/''${cfg.rollback.datasetPath}"'';
        readOnly = true;
        description = "The root dataset, named as ZFS names it, with its pool.";
      };

      snapshot = mkOption {
        type = str;
        default = "empty";
        description = ''
          The snapshot the root dataset is rolled back to. This module does
          not create it.
        '';
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [

    {
      boot.supportedFilesystems = [ "zfs" ];
      services.zfs.autoScrub.enable = true;
    }

    (mkIf cfg.rollback.enable {
      # A failed rollback does not stop the boot, so a wrong pool or path
      # would leave a root that silently keeps its state.
      assertions = [
        {
          assertion = config.fileSystems."/".device == cfg.rollback.dataset;
          message = "theonecfg.storage.zfs-root.rollback: the root file system is ${config.fileSystems."/".device}, not ${cfg.rollback.dataset}";
        }
      ];

      boot.initrd.systemd.services.rollback-root = {
        description = "Rollback ZFS root to ${cfg.rollback.snapshot} snapshot";
        wantedBy = [ "initrd.target" ];
        after = [ "zfs-import-${cfg.rollback.pool}.service" ];
        before = [ "sysroot.mount" ];
        unitConfig.DefaultDependencies = "no";
        serviceConfig.Type = "oneshot";
        path = [ config.boot.zfs.package ];
        script = ''
          zfs rollback -r ${cfg.rollback.dataset}@${cfg.rollback.snapshot} && echo "rollback of ${cfg.rollback.pool} complete"
        '';
      };

      security.sudo.extraConfig = ''
        # rollback results in sudo lectures after each reboot
        Defaults lecture = never
      '';
    })

  ]);
}
