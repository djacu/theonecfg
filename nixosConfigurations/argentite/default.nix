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
    system.stateVersion = "25.05";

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

    theonecfg.hardware.level1techs-usbc-dp14-kvm.enable = true;
    theonecfg.hardware.nvidia-1080ti.enable = true;
    theonecfg.profiles.common.enable = true;
    theonecfg.profiles.desktop.enable = true;

    theonecfg.services.sops.enable = true;
    theonecfg.services.nebula.enable = true;
    # The home router keeps the source port of outgoing UDP, so two
    # machines behind it cannot both talk to the lighthouse from the same
    # port. scheelite has 4242.
    services.nebula.networks.homelab.listen.port = 4243;

    theonecfg.storage.persistence.enable = true;

    theonecfg.storage.zfs-root.enable = true;
    theonecfg.storage.zfs-root.rollback.enable = true;
    theonecfg.storage.zfs-root.rollback.pool = "zroot";

    theonecfg.users.djacu.enable = true;
    users.users.djacu.initialHashedPassword = "$6$TI48LHPoldY069pW$YTQAaocNJcn9dmt5dmyHkhy.wuWjYwoMqTcwgfGlOEAFRZ/vQMM565zE.xZB.dL7pTRZn71zjv9lAeW4YAoq40";
  };
}
