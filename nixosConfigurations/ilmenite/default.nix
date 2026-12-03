{
  config,
  lib,
  pkgs,
  theonecfg,
  ...
}:
{
  imports = [
    ./disko.nix
    ./greeter.nix
    ./hardware.nix
    ./hibernation.nix
    ./impermanence.nix
    ./power.nix

    theonecfg.nixosHardware.framework-intel-core-ultra-series3
  ];
  config = {
    system.stateVersion = "26.05";

    # On a kernel bump, revisit two workarounds in
    # theonecfg.hardware.framework-13-pro: whether the kernel now carries the
    # btintel_pcie sleep fix (7.3.6 or later, no 6.18.y), and the udevadm
    # monitor check described above the ACAD udev rule.
    boot.kernelPackages = pkgs.linuxKernel.packages.linux_6_18;
    # Temporary, for https://github.com/djacu/theonecfg/issues/72. Some
    # reboots leave a firmware error record (BERT) for the next boot, and the
    # journal stops before the kernel's last messages. With this the kernel
    # dumps its log right before it resets the machine; efi_pstore stores
    # the end of it and systemd-pstore moves it to /var/lib/systemd/pstore at
    # the next boot. Every reboot writes EFI variables, so remove this when
    # the trigger is known.
    boot.kernelParams = [ "printk.always_kmsg_dump=1" ];
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.efi.efiSysMountPoint = "/boot";
    boot.supportedFilesystems = [ "zfs" ];
    boot.zfs.devNodes = "/dev/disk/by-id";

    boot.initrd.systemd.services.rollback-root = {
      description = "Rollback ZFS root to empty snapshot";
      wantedBy = [ "initrd.target" ];
      after = [ "zfs-import-zroot.service" ];
      before = [ "sysroot.mount" ];
      unitConfig.DefaultDependencies = "no";
      serviceConfig.Type = "oneshot";
      path = [ config.boot.zfs.package ];
      script = ''
        zfs rollback -r zroot/local/root@empty && echo "rollback of zroot complete"
      '';
    };

    hardware.bluetooth.enable = true;

    # Panther Lake is xe-only. nixos-hardware's shared Intel GPU module
    # still defaults to i915 in the initrd and installs both VAAPI
    # drivers; the Lunar Lake module makes the same two overrides. These are
    # here and not in theonecfg.hardware.framework-13-pro because
    # nixos-hardware declares the options and is imported host by host, so
    # a module loaded on every host cannot set them. Replacing nixos-hardware
    # is the way to move them there.
    hardware.intelgpu.driver = "xe";
    hardware.intelgpu.vaapiDriver = "intel-media-driver";

    networking.hostId = lib.substring 0 8 (builtins.hashString "sha256" config.networking.hostName);

    security.sudo.extraConfig = ''
      # rollback results in sudo lectures after each reboot
      Defaults lecture = never
    '';

    services.zfs.autoScrub.enable = true;

    # Temporary, for https://github.com/djacu/theonecfg/issues/72. The
    # firmware's error record (BERT) is readable only during the boot that
    # reports it, so keep a copy, named after the boot ID. Remove this
    # together with the kernel parameter above.
    systemd.services.bert-save = {
      description = "Save the firmware's boot error record";
      wantedBy = [ "multi-user.target" ];
      unitConfig.ConditionPathExists = "/sys/firmware/acpi/tables/data/BERT";
      serviceConfig = {
        Type = "oneshot";
        LogsDirectory = "bert";
        ExecStart = "${pkgs.coreutils}/bin/cp /sys/firmware/acpi/tables/data/BERT /var/log/bert/%b.bin";
      };
    };

    time.timeZone = "America/Los_Angeles";

    users.mutableUsers = false;
    users.users.root.hashedPassword = "$6$efX.JpKjAey2jrYG$kOt..AuFrPPIVTDncVj7vNkIo4MR/9mYG2SaDV2xpSNDEmk8DRxVNmuMI6hcW.CmD6ZDqdIKCj2MAyHnIdrkl/";

    theonecfg.hardware.framework-13-pro.enable = true;
    theonecfg.hardware.level1techs-usbc-dp14-kvm.enable = true;
    theonecfg.profiles.common.enable = true;
    theonecfg.profiles.desktop.enable = true;
    theonecfg.desktops.plasma.enable = false;
    theonecfg.desktops.niri.enable = true;

    theonecfg.users.djacu.enable = true;
    users.users.djacu.hashedPassword = "$6$2rwKYZ9BS2cMhZgH$8gq493fkRqJbunY3BnnGTe9Xq4VTEV5u9acyeAEpFZ6yZ1IM9bIkIsHQm3E2l7oHj0NzZw9FdlEEGGK25YMan/";
  };
}
