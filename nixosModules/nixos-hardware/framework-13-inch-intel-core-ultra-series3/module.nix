# From nixos-hardware, framework/13-inch/intel-core-ultra-series3/default.nix, at
# 14eac95b1e36fede3d2c7e4f4c659b2ceb5307c1.
# Changed here: the enable flag around it, and each import turned into the
# flag of the file it named.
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

in
{
  options.theonecfg.nixos-hardware.framework-13-inch-intel-core-ultra-series3.enable =
    mkEnableOption "nixos-hardware's framework/13-inch/intel-core-ultra-series3";

  config = mkIf config.theonecfg.nixos-hardware.framework-13-inch-intel-core-ultra-series3.enable {
    theonecfg.nixos-hardware.framework-13-inch-common.enable = true;
    theonecfg.nixos-hardware.framework-13-inch-common-intel.enable = true;

    # Everything is updateable through fwupd
    services.fwupd.enable = true;

    # Absolute minimum
    boot.kernelPackages = lib.mkIf (lib.versionOlder pkgs.linux.version "6.17") (
      lib.mkDefault pkgs.linuxPackages_latest
    );

    # Additional modules for touchscreen/touchpad in initrd (for unl0kr on-screen keyboard)
    boot.initrd.kernelModules = lib.optionals config.boot.initrd.unl0kr.enable [
      "intel_lpss_pci"
      "i2c_hid_acpi"
      "i2c_hid"
      "hid_multitouch"
      "hid_generic"
    ];
  };
}
