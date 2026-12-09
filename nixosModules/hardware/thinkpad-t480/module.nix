# Hardware settings for the Lenovo ThinkPad T480.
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

  cfg = config.theonecfg.hardware.thinkpad-t480;

in
{
  options.theonecfg.hardware.thinkpad-t480.enable =
    mkEnableOption "hardware settings for the Lenovo ThinkPad T480";

  config = mkIf cfg.enable {
    theonecfg.nixos-hardware.lenovo-thinkpad-t480.enable = true;

    # What nixos-generate-config writes for this laptop. The last line stands
    # for its import of nixpkgs' not-detected.nix, which sets only that.
    boot.initrd.availableKernelModules = [
      "xhci_pci"
      "nvme"
      "uas"
      "usb_storage"
      "sd_mod"
    ];
    boot.kernelModules = [ "kvm-intel" ];
    hardware.enableRedistributableFirmware = mkDefault true;
  };
}
