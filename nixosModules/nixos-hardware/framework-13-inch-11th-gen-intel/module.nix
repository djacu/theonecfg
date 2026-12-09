# From nixos-hardware, framework/13-inch/11th-gen-intel/default.nix, at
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
  options.theonecfg.nixos-hardware.framework-13-inch-11th-gen-intel.enable =
    mkEnableOption "nixos-hardware's framework/13-inch/11th-gen-intel";

  config = mkIf config.theonecfg.nixos-hardware.framework-13-inch-11th-gen-intel.enable {
    theonecfg.nixos-hardware.framework-13-inch-common.enable = true;
    theonecfg.nixos-hardware.framework-13-inch-common-intel.enable = true;

    # Requires at least 5.16 for working wi-fi and bluetooth.
    # https://community.frame.work/t/using-the-ax210-with-linux-on-the-framework-laptop/1844/89
    boot.kernelPackages = lib.mkIf (lib.versionOlder pkgs.linux.version "5.16") (
      lib.mkDefault pkgs.linuxPackages_latest
    );

    hardware.framework.laptop13.audioEnhancement.rawDeviceName =
      lib.mkDefault "alsa_output.pci-0000_00_1f.3.analog-stereo";
  };
}
