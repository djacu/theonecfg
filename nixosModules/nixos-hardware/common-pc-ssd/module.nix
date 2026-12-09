# From nixos-hardware, common/pc/ssd/default.nix, at
# 14eac95b1e36fede3d2c7e4f4c659b2ceb5307c1.
# Changed here: the enable flag around it.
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
  options.theonecfg.nixos-hardware.common-pc-ssd.enable =
    mkEnableOption "nixos-hardware's common/pc/ssd";

  config = mkIf config.theonecfg.nixos-hardware.common-pc-ssd.enable {
    services.fstrim.enable = lib.mkDefault true;
  };
}
