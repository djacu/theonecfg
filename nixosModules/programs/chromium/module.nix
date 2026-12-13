{
  config,
  lib,
  ...
}:
let

  inherit (lib.modules)
    mkIf
    ;

  inherit (lib.options)
    mkEnableOption
    ;

  cfg = config.theonecfg.programs.chromium;

in
{

  options.theonecfg.programs.chromium.enable = mkEnableOption "Chromium's policies";

  # Chromium reads policies only from /etc/chromium/policies, so they cannot
  # come from Home Manager. The home module theonecfg.programs.chromium
  # installs the browser.
  config = mkIf cfg.enable {
    programs.chromium.enable = true;
    programs.chromium.extraOpts = {
      # No "AI Mode" buttons in the address bar and on the new tab page.
      AIModeSettings = 1;
      # No saving or filling of addresses, payment cards and the like.
      AutofillSettings = [
        {
          url_pattern = "*";
          blocked_types = [ "all" ];
        }
      ];
      BlockThirdPartyCookies = true;
      MetricsReportingEnabled = false;
      PasswordManagerEnabled = false;
      PasswordManagerPasskeysEnabled = false;
      # No reports of the visited addresses to Google.
      UrlKeyedAnonymizedDataCollectionEnabled = false;
    };
  };

}
