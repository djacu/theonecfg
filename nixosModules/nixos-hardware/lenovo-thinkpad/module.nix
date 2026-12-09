# From nixos-hardware, lenovo/thinkpad/default.nix, at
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
  options.theonecfg.nixos-hardware.lenovo-thinkpad.enable =
    mkEnableOption "nixos-hardware's lenovo/thinkpad";

  config = mkIf config.theonecfg.nixos-hardware.lenovo-thinkpad.enable {
    theonecfg.nixos-hardware.common-pc-laptop.enable = true;

    hardware.trackpoint.enable = lib.mkDefault true;
    hardware.trackpoint.emulateWheel = lib.mkDefault config.hardware.trackpoint.enable;

    # Fingerprint reader: login and unlock with fingerprint (if you add one with `fprintd-enroll`)
    # services.fprintd.enable = true;
  };
}
