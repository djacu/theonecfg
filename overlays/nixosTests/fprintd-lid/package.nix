{
  python3,
  runTheonecfgNixOSTest,
  writers,
}:
let

  # Exercises the patch in overlays/fixes/fprintd: with the lid closed,
  # pam_fprintd must step aside at once and let the password prompt come up.
  # The reader is libfprint's virtual device and the lid is a uinput switch.

  readerSocket = "/run/fprintd-virtual/socket";

  lidFifo = "/run/lid-switch";

  # Sends one command to the virtual reader. The reader only listens while
  # fprintd has the device open, so connecting is retried.
  fpVirtual = writers.writePython3Bin "fp-virtual" { } ''
    import socket
    import sys
    import time

    deadline = time.monotonic() + 15
    while True:
        con = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            con.connect("${readerSocket}")
            break
        except OSError:
            con.close()
            if time.monotonic() > deadline:
                raise
            time.sleep(0.2)
    con.sendall(" ".join(sys.argv[1:]).encode())
    con.shutdown(socket.SHUT_WR)
    sys.stdout.write(con.recv(4096).decode())
  '';

  # Holds a uinput device with a lid switch; the device exists as long as the
  # process. The wanted state, 0 for open or 1 for closed, is written to a
  # FIFO, which appears once the device is there.
  lidSwitch = writers.writePython3Bin "lid-switch" { libraries = [ python3.pkgs.evdev ]; } ''
    import os

    from evdev import UInput, ecodes

    ui = UInput({ecodes.EV_SW: [ecodes.SW_LID]}, name="test lid switch")
    os.mkfifo("${lidFifo}")
    while True:
        with open("${lidFifo}") as fifo:
            for line in fifo:
                ui.write(ecodes.EV_SW, ecodes.SW_LID, int(line))
                ui.syn()
  '';

in
runTheonecfgNixOSTest {
  name = "fprintd-lid";

  nodes.machine =
    { ... }:
    {
      services.fprintd.enable = true;
      # fprintd asks polkit before every call.
      security.polkit.enable = true;
      systemd.services.fprintd = {
        environment.FP_VIRTUAL_DEVICE = readerSocket;
        serviceConfig.RuntimeDirectory = "fprintd-virtual";
      };

      boot.kernelModules = [ "uinput" ];
      systemd.services.lid-switch = {
        wantedBy = [ "multi-user.target" ];
        serviceConfig.ExecStart = "${lidSwitch}/bin/lid-switch";
      };
      # Closing the lid must not suspend the machine under test.
      services.logind.settings.Login.HandleLidSwitch = "ignore";

      users.users.tester = {
        isNormalUser = true;
        password = "tester";
        extraGroups = [ "wheel" ];
      };

      environment.systemPackages = [ fpVirtual ];
    };

  testScript = ''
    from datetime import timedelta

    lid_property = (
        "busctl get-property org.freedesktop.login1 /org/freedesktop/login1"
        " org.freedesktop.login1.Manager LidClosed"
    )


    def set_lid(closed: bool) -> None:
        machine.succeed(f"echo {int(closed)} > ${lidFifo}")
        want = "true" if closed else "false"
        machine.wait_until_succeeds(f"{lid_property} | grep -x 'b {want}'", timeout=timedelta(seconds=15))


    def sudo_with_finger() -> None:
        # stdin is empty, so only the finger can authenticate. The scan is
        # queued by the reader if it arrives before sudo asks for it.
        machine.succeed(
            "rm -f /tmp/sudo.rc;"
            " (runuser -u tester -- sh -c 'sudo -k; timeout 20 sudo -S true < /dev/null;"
            " echo $? > /tmp/sudo.rc' > /tmp/sudo.log 2>&1 &);"
            " fp-virtual SCAN finger1"
        )
        machine.wait_until_succeeds("test -e /tmp/sudo.rc", timeout=timedelta(seconds=30))
        log = machine.succeed("cat /tmp/sudo.log")
        assert machine.succeed("cat /tmp/sudo.rc").strip() == "0", f"sudo did not accept the finger: {log}"
        assert "fingerprint reader" in log, f"sudo did not ask for a finger: {log}"


    machine.wait_for_unit("multi-user.target")
    machine.wait_for_file("${lidFifo}")

    # logind must follow the switch both ways, or the rest proves nothing.
    assert machine.succeed(lid_property).strip() == "b false"
    set_lid(True)
    set_lid(False)

    machine.succeed(
        "(fprintd-enroll -f right-index-finger tester > /tmp/enroll.log 2>&1 &);"
        " fp-virtual SET_ENROLL_STAGES 1; fp-virtual SCAN finger1"
    )
    machine.wait_until_succeeds("grep -c enroll-completed /tmp/enroll.log", timeout=timedelta(seconds=20))

    sudo_with_finger()

    # Lid closed: the password prompt comes at once. Without the patch
    # pam_fprintd waits 30 seconds for a finger first and the timeout fires.
    set_lid(True)
    out = machine.succeed("runuser -u tester -- sh -c 'sudo -k; echo tester | timeout 5 sudo -S true' 2>&1")
    assert "fingerprint reader" not in out, f"sudo asked for a finger with the lid closed: {out}"

    set_lid(False)
    sudo_with_finger()
  '';
}
