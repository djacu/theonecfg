{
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

    networking.hostId = "abc0862c";

    time.timeZone = "America/Los_Angeles";

    users.mutableUsers = false;
    users.users.root.initialHashedPassword = "$6$efX.JpKjAey2jrYG$kOt..AuFrPPIVTDncVj7vNkIo4MR/9mYG2SaDV2xpSNDEmk8DRxVNmuMI6hcW.CmD6ZDqdIKCj2MAyHnIdrkl/";

    theonecfg.nixos-hardware.lenovo-thinkpad-t480.enable = true;
    theonecfg.profiles.common.enable = true;
    theonecfg.profiles.desktop.enable = true;

    theonecfg.storage.persistence.enable = true;

    theonecfg.storage.zfs-root.enable = true;
    theonecfg.storage.zfs-root.rollback.enable = true;
    theonecfg.storage.zfs-root.rollback.pool = "zroot";

    theonecfg.users.djacu.enable = true;
    users.users.djacu.initialHashedPassword = "$6$XfxMt044Az$jyfPvBMkcpPN.s9ZiVQyBjnU5g3x2cFZjBO3okgTENI2YjP6XokJr7QIaREPIcXiS4z5N9HnavEJEk.tneT670";
  };
}
