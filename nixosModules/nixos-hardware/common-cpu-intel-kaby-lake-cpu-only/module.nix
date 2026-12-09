# From nixos-hardware, common/cpu/intel/kaby-lake/cpu-only.nix, at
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
  options.theonecfg.nixos-hardware.common-cpu-intel-kaby-lake-cpu-only.enable =
    mkEnableOption "nixos-hardware's common/cpu/intel/kaby-lake/cpu-only";

  config = mkIf config.theonecfg.nixos-hardware.common-cpu-intel-kaby-lake-cpu-only.enable {
    theonecfg.nixos-hardware.common-cpu-intel-cpu-only.enable = true;

  };
}
