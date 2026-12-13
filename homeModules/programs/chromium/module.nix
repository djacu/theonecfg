{
  config,
  lib,
  ...
}:
let

  inherit (lib.options)
    mkEnableOption
    ;

  inherit (lib.modules)
    mkIf
    ;

  cfg = config.theonecfg.programs.chromium;

in
{

  options.theonecfg.programs.chromium.enable = mkEnableOption "Chromium config";

  config = mkIf cfg.enable {
    programs.chromium = {

      enable = true;

      # What only a policy can turn off, such as the saving of passwords, is
      # in the NixOS module theonecfg.programs.chromium.
      commandLineArgs = [
        # With this switch Chromium also skips the "Continue where you left
        # off" bar it shows at its first three starts.
        "--no-default-browser-check"
        # The card on the new tab page, "Customize Chromium to give your
        # browser a new look". No policy removes it.
        "--disable-features=EnableNtpBrowserPromos"
      ];

    };
  };

}
