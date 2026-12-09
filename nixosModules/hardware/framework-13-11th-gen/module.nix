# Hardware settings for the Framework Laptop 13 (11th Gen Intel Core).
{
  config,
  lib,
  ...
}:
let

  inherit (lib.modules)
    mkDefault
    mkIf
    ;

  inherit (lib.options)
    mkEnableOption
    ;

  cfg = config.theonecfg.hardware.framework-13-11th-gen;

in
{
  options.theonecfg.hardware.framework-13-11th-gen.enable =
    mkEnableOption "hardware settings for the Framework Laptop 13 (11th Gen Intel Core)";

  config = mkIf cfg.enable {
    theonecfg.nixos-hardware.framework-13-inch-11th-gen-intel.enable = true;

    # What nixos-generate-config writes for this laptop. The last line stands
    # for its import of nixpkgs' not-detected.nix, which sets only that.
    boot.initrd.availableKernelModules = [
      "xhci_pci"
      "thunderbolt"
      "nvme"
      "uas"
      "sd_mod"
    ];
    boot.kernelModules = [ "kvm-intel" ];
    hardware.enableRedistributableFirmware = mkDefault true;
  };
}
