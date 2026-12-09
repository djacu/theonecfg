# From nixos-hardware, framework/kmod.nix, at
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
  options.theonecfg.nixos-hardware.framework-kmod.enable =
    mkEnableOption "nixos-hardware's framework/kmod";

  options.hardware.framework.enableKmod =
    (lib.mkEnableOption "the community-created Framework kernel module that allows interacting with the embedded controller from sysfs.")
    // {
      # enable by default on NixOS >= 24.05 and kernel >= 6.10
      default = lib.versionAtLeast config.boot.kernelPackages.kernel.version "6.10";
      defaultText = "enabled by default if kernel >= 6.10";
    };

  config = mkIf config.theonecfg.nixos-hardware.framework-kmod.enable (
    lib.mkIf config.hardware.framework.enableKmod {
      assertions = [
        {
          assertion = lib.versionAtLeast config.boot.kernelPackages.kernel.version "6.10";
          message = "The framework laptop kernel module requires Linux 6.10 or above";
        }
      ];

      boot = {
        extraModulePackages = with config.boot.kernelPackages; [
          framework-laptop-kmod
        ];

        # https://github.com/DHowett/framework-laptop-kmod?tab=readme-ov-file#usage
        kernelModules = [
          "cros_ec"
          "cros_ec_lpcs"
        ];
      };
    }
  );
}
