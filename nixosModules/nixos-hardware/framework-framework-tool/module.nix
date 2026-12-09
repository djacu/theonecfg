# From nixos-hardware, framework/framework-tool.nix, at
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
  options.theonecfg.nixos-hardware.framework-framework-tool.enable =
    mkEnableOption "nixos-hardware's framework/framework-tool";

  config = mkIf config.theonecfg.nixos-hardware.framework-framework-tool.enable {
    environment.systemPackages = [ pkgs.framework-tool ];
  };
}
