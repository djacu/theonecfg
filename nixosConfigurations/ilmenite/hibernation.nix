# Suspend-then-hibernate for ilmenite. Design and verified facts:
# docs/plans/completed/ilmenite-hibernation.md.
{
  # The ZFS module puts `nohibernate` on the kernel command line unless this
  # is set, and asserts that the root pool is not force-imported: a forced
  # import under a kernel that is about to resume corrupts the pool.
  boot.zfs.unsafeAllowHibernation = true;

  # First host in the fleet with `false`. The hostid is a fixed hash of the
  # hostname and is present in the initrd, so a crash on this machine imports
  # without -f. Recovery from a refused import is zfs_force=1 typed into the
  # systemd-boot editor, which stays enabled.
  boot.zfs.forceImportRoot = false;

  # Upstream orders nothing between the pool import and the resume unit, so
  # on a resume boot the initrd could import, roll back, and mount the pool
  # before the kernel swaps in the hibernated session. The resume unit binds
  # to the swap mapper, so this also waits for the swap unlock. The second
  # entry waits for the pool container explicitly instead of through the
  # import script's 60-second device retry loop.
  boot.initrd.systemd.services.zfs-import-zroot.after = [
    "systemd-hibernate-resume.service"
    "systemd-cryptsetup@cryptzroot.service"
  ];

  # What "sleep" means to systemd. On battery: s2idle, then one wake at
  # 30 min that hibernates. SuspendEstimationSec matches the delay so
  # systemd adds no extra estimation wake before it knows a drain rate; once
  # it has one, a low battery can bring the check forward. On AC nothing
  # sleeps the laptop by itself; after a manual suspend on AC the deadline is
  # re-armed at every wake, so it wakes briefly every 30 min, checks, and
  # suspends again; unplug it and it hibernates at the next check. The
  # firmware battery alarm is disabled by theonecfg.hardware.framework-13-pro.
  systemd.sleep.settings.Sleep = {
    HibernateDelaySec = "30min";
    HibernateOnACPower = false;
    SuspendEstimationSec = "30min";
  };

  # Lid handling. logind acts on the lid at the login screen and in the niri
  # session alike, since nothing there takes the lid over. On AC the lid does
  # nothing. The power profile, the power button and idle sleep are in
  # power.nix and the Noctalia home module.
  services.logind.settings.Login.HandleLidSwitch = "suspend-then-hibernate";
  services.logind.settings.Login.HandleLidSwitchExternalPower = "ignore";

  # The hibernation image may not exceed about half of RAM, and the ZFS ARC
  # counts towards it: the kernel's one reclaim pass cannot shed tens of
  # gigabytes of ARC, and a 55 GB ARC aborted hibernation with "Image
  # allocation is 5925659 pages short" (verification test 2d). Cap the ARC at
  # a quarter of RAM so the image always fits with room for applications.
  # The initrd copies this file, so the cap applies from the first import.
  boot.extraModprobeConfig = ''
    options zfs zfs_arc_max=17179869184
  '';
}
