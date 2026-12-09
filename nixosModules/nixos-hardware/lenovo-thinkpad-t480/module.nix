# From nixos-hardware, lenovo/thinkpad/t480/default.nix, at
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
  options.theonecfg.nixos-hardware.lenovo-thinkpad-t480.enable =
    mkEnableOption "nixos-hardware's lenovo/thinkpad/t480";

  config = mkIf config.theonecfg.nixos-hardware.lenovo-thinkpad-t480.enable {
    theonecfg.nixos-hardware.common-cpu-intel-kaby-lake.enable = true;
    theonecfg.nixos-hardware.common-pc-ssd.enable = true;
    theonecfg.nixos-hardware.lenovo-thinkpad.enable = true;

    services.throttled.enable = lib.mkDefault true;
  };
}
