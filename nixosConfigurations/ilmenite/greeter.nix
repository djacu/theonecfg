{ pkgs, ... }:
let

  # Monitors are named by make, model and serial, as `niri msg outputs`
  # reports them: connector names change with the port, dock or KVM a
  # monitor is on. The laptop panel has no serial.
  laptop = "China Star Optoelectronics Technology Co., Ltd MND508ZB1-1";
  samsung = "Samsung Electric Company Odyssey G95NC HNTY301614";
  # Home desk: the main screen, and left of it one turned into portrait.
  dellMain = "Dell Inc. DELL U2718Q 4K8X788B12UL";
  dellPortrait = "Dell Inc. DELL U2718Q 4K8X788B1UUL";

  wallpapers = "${pkgs.theonecfg-wallpapers}/share/backgrounds/theonecfg";

in
{
  # The login screen's monitors, as in the niri output blocks of the home
  # configuration. Each entry ends with ";": the greeter splits a list
  # without one at spaces.
  services.displayManager.noctalia-greeter.settings.output = {
    layout = "${dellMain}:1440,560; ${dellPortrait}:0,0;";
    transforms = "${dellPortrait}:270;";
    # A monitor without an entry gets a scale worked out from its size, which
    # for the Samsung is 1.44. The session draws it at 1, and so does its
    # wallpaper, made for 7680x2160 pixels.
    scales = "${samsung}:1; ${dellMain}:1.5; ${dellPortrait}:1.5; ${laptop}:1.7;";
  };

  # The wallpapers of the home configuration. The laptop panel's is the
  # default, which a monitor with no entry of its own also gets.
  services.displayManager.noctalia-greeter.settings.appearance.wallpaper.path =
    "${wallpapers}/wallpaper-2880x1920.svg";
  # A key that is not a connector name needs the patch in
  # overlays/fixes/noctalia-greeter.
  services.displayManager.noctalia-greeter.settings.appearance.wallpapers = {
    ${samsung}.path = "${wallpapers}/wallpaper-7680x2160.svg";
    ${dellMain}.path = "${wallpapers}/wallpaper-3840x2160.svg";
    ${dellPortrait}.path = "${wallpapers}/wallpaper-2160x3840.svg";
  };
}
