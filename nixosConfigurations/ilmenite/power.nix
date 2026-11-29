# Power policy that a desktop's power daemon would otherwise provide.
# Design: docs/plans/active/ilmenite-niri-desktop.md.
{ config, pkgs, ... }:
{
  # Plasma's module used to turn these on.
  services.power-profiles-daemon.enable = true;
  services.upower.enable = true;

  # UPower's default at the critical level is hybrid sleep, which has never
  # been tested on this machine; hibernate has. The thresholds stay at
  # UPower's defaults. Not tested by draining the battery.
  services.upower.criticalPowerAction = "Hibernate";

  # niri's own power-button handling is turned off in its config because it
  # calls a plain suspend, which never hibernates. logind's default would be
  # power off.
  services.logind.settings.Login.HandlePowerKey = "suspend-then-hibernate";

  # Performance on AC, balanced on battery. PowerDevil used to do this.
  #
  # Wanted by graphical.target, not multi-user.target: the daemon orders
  # itself after multi-user.target, and a unit wanted by that target and
  # ordered after the daemon is dropped by systemd to break the loop.
  systemd.services.power-profile-ac = {
    description = "Set the power profile from the AC adapter state";
    wantedBy = [ "graphical.target" ];
    after = [ "power-profiles-daemon.service" ];
    requires = [ "power-profiles-daemon.service" ];
    path = [ pkgs.power-profiles-daemon ];
    serviceConfig.Type = "oneshot";
    script = ''
      set_profile() {
        read -r online < /sys/class/power_supply/ACAD/online
        if [ "$online" = 1 ]; then profile=performance; else profile=balanced; fi
        powerprofilesctl set "$profile"
      }
      set_profile
      # The adapter's first event can carry a stale state, and a start request
      # that arrives while this is running is merged, not queued.
      sleep 2
      set_profile
    '';
  };

  # shortcut: after the KVM is power-cycled while attached, the SoC stops
  # raising DP hotplug on those USB-C ports until reboot. Unplugged monitors
  # then stay "connected", so logind treats the laptop as docked and ignores
  # the lid, and replugged ones stay dark. A forced probe still finds the true
  # state over AUX, so the udev rule below starts this on every USB-C partner
  # change. Remove once FrameworkComputer/SoftwareFirmwareIssueTracker#319 or
  # drm/xe#9595 is fixed.
  systemd.services.dp-reprobe = {
    description = "Re-probe the external DisplayPort connectors";
    serviceConfig.Type = "oneshot";
    script = ''
      probe() {
        for status in /sys/class/drm/card*-DP-*/status; do
          echo detect > "$status"
        done
      }
      probe
      # DP alt mode can come up a while after the attach: probe again 3, 10
      # and 30 s after it.
      for wait in 3 7 20; do
        sleep "$wait"
        probe
      done
    '';
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="power_supply", KERNEL=="ACAD", ACTION=="change", RUN+="${config.systemd.package}/bin/systemctl --no-block start power-profile-ac.service"

    # Let a keyboard behind a hub (the KVM, a dock) wake the laptop: hubs start
    # with wakeup off and do not pass on its signal. Root hubs stay off: arming
    # one also arms wake on disconnect, and the webcam drops off USB in s2idle,
    # so every suspend would end at once. "bind", because power/wakeup appears
    # only once the device is configured, after "add".
    ACTION=="bind", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{bDeviceClass}=="09", ATTR{devpath}!="0", ATTR{power/wakeup}="enabled"

    # See dp-reprobe above.
    SUBSYSTEM=="typec", ENV{DEVTYPE}=="typec_partner", ACTION=="add|remove", RUN+="${config.systemd.package}/bin/systemctl --no-block start dp-reprobe.service"
  '';

  # The charger can change while asleep.
  powerManagement.resumeCommands = ''
    ${config.systemd.package}/bin/systemctl --no-block start power-profile-ac.service
  '';
}
