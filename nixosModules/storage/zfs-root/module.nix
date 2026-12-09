{
  config,
  lib,
  utils,
  ...
}:
let

  inherit (lib.attrsets)
    listToAttrs
    nameValuePair
    ;

  inherit (lib.lists)
    any
    filter
    head
    unique
    ;

  inherit (lib.modules)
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
    splitString
    ;

  inherit (lib.types)
    bool
    ints
    str
    ;

  cfg = config.theonecfg.storage.zfs-root;

  # The pools nixpkgs imports in the initrd, by the rule of its ZFS module,
  # which does not expose the list.
  rootPools = unique (
    map (fs: head (splitString "/" fs.device)) (
      filter (fs: fs.fsType == "zfs" && utils.fsNeededForBoot fs) config.system.build.fileSystems
    )
  );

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

    allowHibernation = {
      enable = mkOption {
        type = bool;
        default = false;
        description = ''
          Whether to allow hibernation on a host whose root is on ZFS. nixpkgs
          calls this unsafe.

          This sets what the ZFS side needs: `boot.zfs.unsafeAllowHibernation`,
          no forced import of the root pool, the import of every pool needed
          for boot ordered after the resume decision, and a cap on the ARC.
          Without a forced import, a pool last used under another host ID is
          refused at boot until `zfs_force=1` is given on the kernel command
          line.

          It does not make hibernation safe by itself. Left to the host: a
          resume device with room for the image, and never importing the pool
          from another system, or booting with `noresume`, while a hibernation
          image may exist.

          In use on one machine, with swap and the pool in separate LUKS
          containers.
        '';
      };

      arcMax = mkOption {
        type = ints.positive;
        example = 17179869184;
        description = ''
          Upper limit of the ZFS ARC, in bytes. The ARC counts towards the
          hibernation image, which may not exceed about half of RAM.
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
        # Counts as started once it has run, so a second start of initrd.target
        # in the same boot, as when emergency mode is left, does not roll back
        # again.
        serviceConfig.RemainAfterExit = true;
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

    # Design and verified facts: docs/plans/completed/ilmenite-hibernation.md.
    (mkIf cfg.allowHibernation.enable {
      assertions = [
        {
          # The resume device is then set at evaluation. Without the
          # parameter the initrd finds an image only through the
          # HibernateLocation EFI variable that systemd writes when it
          # hibernates.
          assertion = any (hasPrefix "resume=") config.boot.kernelParams;
          message = "theonecfg.storage.zfs-root.allowHibernation: no resume device is set; see boot.resumeDevice";
        }
        {
          assertion = rootPools != [ ];
          message = "theonecfg.storage.zfs-root.allowHibernation: found no ZFS pool that is needed for boot";
        }
      ]
      ++ map (pool: {
        # nixpkgs' import unit has a script. A unit that exists only because
        # this module added an ordering to it has none.
        assertion = config.boot.initrd.systemd.services."zfs-import-${pool}".script != "";
        message = "theonecfg.storage.zfs-root.allowHibernation: the initrd has no import unit for pool ${pool}";
      }) rootPools;

      # The ZFS module puts `nohibernate` on the kernel command line unless
      # this is set, and asserts that the root pool is not force-imported: a
      # forced import under a kernel that is about to resume corrupts the
      # pool.
      boot.zfs.unsafeAllowHibernation = true;
      boot.zfs.forceImportRoot = false;

      # Upstream orders nothing between the pool import and the resume unit,
      # so on a resume boot the initrd could import, roll back, and mount the
      # pool before the kernel swaps in the hibernated session.
      boot.initrd.systemd.services = listToAttrs (
        map (
          pool: nameValuePair "zfs-import-${pool}" { after = [ "systemd-hibernate-resume.service" ]; }
        ) rootPools
      );

      # The hibernation image may not exceed about half of RAM, and the ZFS
      # ARC counts towards it: the kernel's one reclaim pass cannot shed tens
      # of gigabytes of ARC, and a 55 GB ARC aborted hibernation with "Image
      # allocation is 5925659 pages short". The initrd copies this file, so
      # the cap applies from the first import.
      boot.extraModprobeConfig = ''
        options zfs zfs_arc_max=${toString cfg.allowHibernation.arcMax}
      '';
    })

  ]);
}
