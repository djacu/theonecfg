# Hardware settings and workarounds for the Framework Laptop 13 Pro with an
# Intel Core Ultra Series 3 processor. The "verification test" numbers in the
# comments are the tests in
# docs/investigations/ilmenite-hibernation-verification.md.
{
  config,
  lib,
  pkgs,
  ...
}:
let

  inherit (lib.modules)
    mkDefault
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
    enable = mkEnableOption "hardware settings and workarounds for the Framework Laptop 13 Pro (Intel Core Ultra Series 3)";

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

    {
      theonecfg.nixos-hardware.framework-13-inch-intel-core-ultra-series3.enable = true;

      # Panther Lake is xe-only. The shared Intel GPU module defaults to i915
      # in the initrd and installs both VAAPI drivers; nixos-hardware's Lunar
      # Lake module makes the same two overrides.
      hardware.intelgpu.driver = "xe";
      hardware.intelgpu.vaapiDriver = "intel-media-driver";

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
      hardware.cpu.intel.npu.enable = true;
      hardware.enableRedistributableFirmware = mkDefault true;
    }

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
      # The alarm decides how systemd's suspend-then-hibernate handles a low
      # battery while suspended. Above 0, systemd leaves it to the firmware: it
      # expects the alarm to wake the machine and the SMBIOS wake-up type to
      # read "APM Timer". At 0, systemd estimates the discharge rate and wakes
      # to check by itself. This rule picks the second. The firmware's way is
      # untested on this machine; on other Framework 13 models the wake-up type
      # read "Power Switch" after a timed wake
      # (https://github.com/systemd/systemd/issues/35743).
      #
      # The rule holds only until the next resume. The kernel's battery driver
      # puts the default back when it finds 0 after a suspend or a hibernate
      # (battery_notify in drivers/acpi/battery.c, read in 6.18.64) and sends
      # no event, so the rule runs again only at the next battery event, such
      # as plugging or unplugging the charger. Fifteen minutes on battery
      # brought none (2026-12-06).
      #
      # The rule does not decide whether the timed wake hibernates. Either way
      # systemd polls its timer once after the wake, and the kernel sets the
      # RTC wake alarm in whole seconds, rounded down. When the machine is
      # back before the timer has expired, systemd takes the wake for a manual
      # one and does not hibernate: 9 of 32 timed wakes between 2026-10-04 and
      # 2026-12-05 (https://github.com/systemd/systemd/issues/38193). With the
      # lid closed, logind suspends again about 30 seconds later and the next
      # timer gets another try. Verification test 3a was such a miss, 119.3 s
      # against a 120 s timer; it was recorded as a wake-up type problem, and
      # this rule was added for it.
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
