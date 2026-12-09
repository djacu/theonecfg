# From nixos-hardware, common/gpu/intel/kaby-lake/default.nix, at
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
  options.theonecfg.nixos-hardware.common-gpu-intel-kaby-lake.enable =
    mkEnableOption "nixos-hardware's common/gpu/intel/kaby-lake";

  config = mkIf config.theonecfg.nixos-hardware.common-gpu-intel-kaby-lake.enable {
    theonecfg.nixos-hardware.common-gpu-intel.enable = true;

    boot.kernelParams = [
      "i915.enable_guc=2"
      "i915.enable_fbc=1"
      "i915.enable_psr=2"
    ];

    hardware.intelgpu = {
      computeRuntime = "legacy";
      vaapiDriver = "intel-media-driver";
    };
  };
}
