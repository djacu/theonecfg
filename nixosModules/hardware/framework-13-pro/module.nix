# Workarounds for the Framework Laptop 13 Pro with an Intel Core Ultra
# Series 3 processor. The "verification test" numbers in the comments are
# the tests in docs/investigations/ilmenite-hibernation-verification.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let

  inherit (lib.modules)
    mkIf
    mkMerge
    ;

  inherit (lib.options)
    mkEnableOption
    ;

  cfg = config.theonecfg.hardware.framework-13-pro;

in
{
  options.theonecfg.hardware.framework-13-pro = {
    enable = mkEnableOption "workarounds for the Framework Laptop 13 Pro (Intel Core Ultra Series 3)";

    bluetoothSleepUnload.enable = mkEnableOption "unloading the Bluetooth driver around sleep" // {
      default = true;
    };

    batteryAlarmOff.enable = mkEnableOption "turning the firmware battery alarm off" // {
      default = true;
    };

    acAdapterReread.enable =
      mkEnableOption "reading the AC adapter state again after each adapter event"
      // {
        default = true;
      };

    acPowerProfile.enable = mkEnableOption "the performance power profile on AC and the balanced profile on battery";

    usbHubWake.enable = mkEnableOption "waking from sleep through USB hubs. This needs the kernel patch in overlays/fixes/linux-xhci-built-in-wake, which is applied to linux_6_18 only";
  };

  config = mkIf cfg.enable (mkMerge [

    (mkIf cfg.bluetoothSleepUnload.enable {
      # Intel Bluetooth over PCIe (btintel_pcie) intermittently refuses to enter
      # D3 from its sleep callbacks on this controller; the kernel then rolls a
      # hibernate back after the image is written and the laptop stays on
      # (verification test 2a). So unload the module before every sleep and
      # reload it after. The unit follows sleep.target's documented pattern:
      # started before the target, stopped when the target is torn down after
      # resume.
      #
      # The stop only queues the reload, which runs in its own unit. On 6.18 the
      # reload's probe oopsed once and then never returned, and that modprobe
      # could not be killed. When the reload was this unit's ExecStop, the unit
      # stayed in "stopping" and held the next sleep for 13 minutes (verification
      # test 2f). The oops is patched in overlays/fixes/linux-btintel-pcie-null-hdev.
      # Should a reload hang for another reason, it shows as a failed
      # btintel-pcie-reload and each later sleep attempt fails within about a
      # minute; sleep and Bluetooth then need a reboot, since the freezer cannot
      # freeze the stuck modprobe.
      #
      # That patch is applied to linux_6_18 only, so this block needs a host
      # that pins that kernel from this repository's package set.
      #
      # The D3 fix is mainline 12997a385f71 and 4f6ead67b93b, backported in
      # 7.3.6. 6.18 lacks the code they change, so no 6.18.y will carry it.
      # Remove both units once the pin's kernel is 7.3.6 or later, which needs a
      # ZFS release that supports 7.3; 2.4.4 stops at 7.2.
      systemd.services.btintel-pcie-sleep = {
        description = "Unload btintel_pcie around sleep";
        wantedBy = [ "sleep.target" ];
        before = [ "sleep.target" ];
        # Lets a reload still running from the last resume finish first.
        after = [ "btintel-pcie-reload.service" ];
        unitConfig.StopWhenUnneeded = true;
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${pkgs.kmod}/bin/modprobe -r btintel_pcie";
          ExecStop = "${config.systemd.package}/bin/systemctl --no-block start btintel-pcie-reload.service";
          TimeoutStartSec = "15s";
          TimeoutStopSec = "5s";
        };
      };

      systemd.services.btintel-pcie-reload = {
        description = "Reload btintel_pcie after sleep";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.kmod}/bin/modprobe btintel_pcie";
          TimeoutStartSec = "15s";
          TimeoutStopSec = "5s";
        };
      };
    })

    (mkIf cfg.batteryAlarmOff.enable {
      # systemd's suspend-then-hibernate takes the firmware battery-alarm path
      # when the battery exposes an alarm, and on that path it decides whether a
      # wake was the timer by reading the SMBIOS wake-up type, which this
      # firmware does not update on a resume from s2idle: the timed wake was
      # treated as manual and the machine stayed on (verification test 3).
      # With the trip point disabled the alarm reads 0 and systemd uses its own
      # timer loop, which also handles the low-battery estimate.
      services.udev.extraRules = ''
        SUBSYSTEM=="power_supply", KERNEL=="BAT1", ATTR{alarm}="0"
      '';
    })

    # This block is before the acAdapterReread block so that its udev rule
    # comes first: on an adapter event the service is then started before the
    # other rule's program begins its one-second wait.
    (mkIf cfg.acPowerProfile.enable {
      # Performance on AC, balanced on battery. Off by default: a desktop's
      # own power daemon may set the profile too, and the two would fight.
      # Design: docs/plans/completed/ilmenite-niri-desktop.md.
      services.power-profiles-daemon.enable = true;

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

      services.udev.extraRules = ''
        SUBSYSTEM=="power_supply", KERNEL=="ACAD", ACTION=="change", RUN+="${config.systemd.package}/bin/systemctl --no-block start power-profile-ac.service"
      '';

      # The charger can change while asleep.
      powerManagement.resumeCommands = ''
        ${config.systemd.package}/bin/systemctl --no-block start power-profile-ac.service
      '';
    })

    (mkIf cfg.acAdapterReread.enable {
      # This firmware notifies the ACPI AC device before the adapter state has
      # changed. drivers/acpi/ac.c reads the state once in the notify handler
      # and never again (its grace delay is keyed on a DMI table of two other
      # machines), so on an unplug the change uevent still carried ONLINE=1.
      # upower reads sysfs a few milliseconds later and sometimes loses the
      # race, then reports AC until the next plug event, and anything that
      # follows UPower stays on the AC state while on battery. (The
      # acPowerProfile block's service also runs on these events.) So a second after
      # every adapter event, re-read the state and re-emit the event if the
      # original carried a stale value. The re-emitted event carries the fresh
      # value, so it does not re-emit again. Do not re-emit from the battery's
      # change event instead: that looped once a second, with a battery event
      # following each re-emitted adapter event; the cause was not identified.
      # Observed with udevadm monitor 2026-10-25.
      #
      # Keep the rule through kernel and firmware bumps; it is a no-op once the
      # kernel's own event carries the settled value. To check whether that has
      # happened, run `udevadm monitor -u -p -s power_supply` through a few
      # unplugs. The rule can go once the first ACAD event of every unplug
      # carries POWER_SUPPLY_ONLINE=0.
      services.udev.extraRules = ''
        SUBSYSTEM=="power_supply", KERNEL=="ACAD", ACTION=="change", RUN+="${pkgs.writeShellScript "acad-reread" ''
          sleep 1
          read -r online < /sys/class/power_supply/ACAD/online
          [ "$online" = "$POWER_SUPPLY_ONLINE" ] || echo change > /sys/class/power_supply/ACAD/uevent
        ''}"
      '';
    })

    (mkIf cfg.usbHubWake.enable {
      # Let a keyboard behind a hub (a KVM, a dock) wake the laptop, and
      # plugging a KVM or a dock in while asleep: hubs start with wakeup off
      # and do not pass on a keyboard's signal, and only an armed root hub wakes
      # on connect. An armed root hub also wakes on disconnect; the webcam drops
      # off USB in s2idle, and overlays/fixes/linux-xhci-built-in-wake keeps that
      # from ending each suspend. Hubs present at boot are bound in the initrd,
      # before these rules load, and coldplug replays only "add"; a hub plugged
      # in later gets power/wakeup only once configured, after "add", hence
      # "bind" too.
      #
      # That patch is applied to linux_6_18 only, so this block needs a host
      # that pins that kernel from this repository's package set. Off by
      # default: without the patch every suspend ends at once.
      services.udev.extraRules = ''
        ACTION=="add|bind", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{bDeviceClass}=="09", TEST=="power/wakeup", ATTR{power/wakeup}="enabled"
      '';
    })

  ]);
}
