let

  # Monitors are named by make, model and serial, as `niri msg outputs`
  # reports them: connector names change with the port, dock or KVM a
  # monitor is on. The laptop panel has no serial.
  laptop = "China Star Optoelectronics Technology Co., Ltd MND508ZB1-1";
  # Home desk: the main screen, and left of it one turned into portrait.
  dellMain = "Dell Inc. DELL U2718Q 4K8X788B12UL";
  dellPortrait = "Dell Inc. DELL U2718Q 4K8X788B1UUL";

in
{
  # The login screen's monitors, as in the niri output blocks of the home
  # configuration. Each entry ends with ";": the greeter splits a list
  # without one at spaces.
  services.displayManager.noctalia-greeter.settings.output = {
    layout = "${dellMain}:1440,560; ${dellPortrait}:0,0;";
    transforms = "${dellPortrait}:270;";
    # The Samsung has no entry: the greeter picks scale 1 for it by itself.
    scales = "${dellMain}:1.5; ${dellPortrait}:1.5; ${laptop}:1.7;";
  };
}
