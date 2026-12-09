{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ./disko.nix
    ./hardware.nix
  ];
  config = {
    system.stateVersion = "24.05";

    boot.kernelPackages = pkgs.linuxKernel.packages.linux_6_18;
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.efi.efiSysMountPoint = "/boot";
    boot.zfs.forceImportRoot = true;

    hardware.bluetooth.enable = true;

    networking.hostId = lib.substring 0 8 (builtins.hashString "sha256" config.networking.hostName);

    time.timeZone = "America/Los_Angeles";

    users.mutableUsers = false;
    users.users.root.initialHashedPassword = "$6$efX.JpKjAey2jrYG$kOt..AuFrPPIVTDncVj7vNkIo4MR/9mYG2SaDV2xpSNDEmk8DRxVNmuMI6hcW.CmD6ZDqdIKCj2MAyHnIdrkl/";

    theonecfg.nixos-hardware.framework-13-inch-11th-gen-intel.enable = true;
    theonecfg.profiles.common.enable = true;
    theonecfg.profiles.desktop.enable = true;

    theonecfg.storage.persistence.enable = true;

    theonecfg.storage.zfs-root.enable = true;
    theonecfg.storage.zfs-root.rollback.enable = true;
    theonecfg.storage.zfs-root.rollback.pool = "zroot";

    theonecfg.users.djacu.enable = true;
    users.users.djacu.initialHashedPassword = "$6$iyFE.L69qMM0gMOK$Yfy/1JtQ00WG7SEgmlM/PrEwlraHqoxuPFB68kUTuFBcI0QxPsCi3UbQRO69SPkMT9lhxuLBtIjPr4pSwVkir0";
  };
}
