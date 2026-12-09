# From nixos-hardware, common/cpu/intel/cpu-only.nix, at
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
  options.theonecfg.nixos-hardware.common-cpu-intel-cpu-only.enable =
    mkEnableOption "nixos-hardware's common/cpu/intel/cpu-only";

  config = mkIf config.theonecfg.nixos-hardware.common-cpu-intel-cpu-only.enable {
    hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  };
}
