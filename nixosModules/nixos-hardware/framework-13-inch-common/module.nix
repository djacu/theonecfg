# From nixos-hardware, framework/13-inch/common/default.nix, at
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
  options.theonecfg.nixos-hardware.framework-13-inch-common.enable =
    mkEnableOption "nixos-hardware's framework/13-inch/common";

  config = mkIf config.theonecfg.nixos-hardware.framework-13-inch-common.enable {
    theonecfg.nixos-hardware.common-pc-laptop.enable = true;
    theonecfg.nixos-hardware.common-pc-ssd.enable = true;
    theonecfg.nixos-hardware.framework-kmod.enable = true;
    theonecfg.nixos-hardware.framework-framework-tool.enable = true;
    theonecfg.nixos-hardware.framework-13-inch-common-classic-audio.enable = true;

    # Fix TRRS headphones missing a mic
    # https://community.frame.work/t/headset-microphone-on-linux/12387/3
    boot.extraModprobeConfig = lib.mkIf (lib.versionOlder config.boot.kernelPackages.kernel.version "6.6.8") ''
      options snd-hda-intel model=dell-headset-multi
    '';

    # For fingerprint support
    services.fprintd.enable = lib.mkDefault true;

    # Custom udev rules
    services.udev.extraRules = ''
      # Ethernet expansion card support
      ACTION=="add", SUBSYSTEM=="usb", ATTR{idVendor}=="0bda", ATTR{idProduct}=="8156", ATTR{power/autosuspend}="20"
    '';

    # Fix font sizes in X
    # services.xserver.dpi = 200;

    # Needed for desktop environments to detect/manage display brightness
    hardware.sensor.iio.enable = lib.mkDefault true;
  };
}
