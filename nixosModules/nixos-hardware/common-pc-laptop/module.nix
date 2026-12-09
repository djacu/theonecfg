# From nixos-hardware, common/pc/laptop/default.nix, at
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
  options.theonecfg.nixos-hardware.common-pc-laptop.enable =
    mkEnableOption "nixos-hardware's common/pc/laptop";

  config = mkIf config.theonecfg.nixos-hardware.common-pc-laptop.enable {
    theonecfg.nixos-hardware.common-pc.enable = true;

    services.tlp.enable = lib.mkDefault (
      !config.services.power-profiles-daemon.enable && !config.services.tuned.enable
    );
  };
}
