{
  config,
  lib,
  ...
}:
let

  inherit (lib.lists)
    any
    elem
    ;

  inherit (lib.modules)
    mkIf
    ;

  inherit (lib.options)
    mkOption
    ;

  inherit (lib.strings)
    hasPrefix
    ;

  inherit (lib.types)
    bool
    str
    ;

  cfg = config.theonecfg.power.suspend-then-hibernate;

in
{
  options.theonecfg.power.suspend-then-hibernate = {
    enable = mkOption {
      type = bool;
      default = false;
      description = ''
        Whether to suspend on battery and hibernate after a delay, from the
        lid, the power key and a critical battery.

        A session that takes the lid or the power key over from logind, as a
        desktop's power daemon does, decides those two itself. The delay and
        the critical battery action apply there too.
      '';
    };

    delay = mkOption {
      type = str;
      default = "30min";
      description = "How long the machine stays suspended on battery before it hibernates, as a systemd time span.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        # The resume device is then set at evaluation. Without the parameter
        # the initrd finds an image only through the HibernateLocation EFI
        # variable that systemd writes when it hibernates.
        assertion = any (hasPrefix "resume=") config.boot.kernelParams;
        message = "theonecfg.power.suspend-then-hibernate: no resume device is set; see boot.resumeDevice";
      }
      {
        assertion = !(elem "nohibernate" config.boot.kernelParams);
        message = "theonecfg.power.suspend-then-hibernate: `nohibernate` is on the kernel command line. A ZFS root puts it there unless theonecfg.storage.zfs-root.allowHibernation is on, and so does security.protectKernelImage.";
      }
    ];

    # What "sleep" means to systemd. On battery: suspend, then one wake after
    # the delay that hibernates. SuspendEstimationSec matches the delay so
    # systemd adds no extra estimation wake before it knows a drain rate; once
    # it has one, a low battery can bring the check forward. On AC nothing
    # sleeps the machine by itself; after a manual suspend on AC the deadline
    # is re-armed at every wake, so it wakes briefly after each delay, checks,
    # and suspends again; unplug it and it hibernates at the next check.
    systemd.sleep.settings.Sleep = {
      HibernateDelaySec = cfg.delay;
      HibernateOnACPower = false;
      SuspendEstimationSec = cfg.delay;
    };

    # logind acts on the lid and the power key unless the session has taken
    # them over. On AC the lid does nothing. logind's default for the power
    # key would be power off.
    services.logind.settings.Login = {
      HandleLidSwitch = "suspend-then-hibernate";
      HandleLidSwitchExternalPower = "ignore";
      HandlePowerKey = "suspend-then-hibernate";
    };

    # UPower's default at the critical level is hybrid sleep. The thresholds
    # stay at UPower's defaults.
    services.upower.enable = true;
    services.upower.criticalPowerAction = "Hibernate";
  };
}
