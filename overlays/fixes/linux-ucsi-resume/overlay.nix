_final: prev:
let

  inherit (prev.lib.attrsets)
    recurseIntoAttrs
    ;

in
{
  # After some resumes, the EC of ilmenite (Framework Laptop 13 Pro, Intel Core
  # Ultra Series 3) stops raising USB-C (UCSI) notifications until it is reset.
  # ucsi_resume_work() gives up after one failed try, so port and charger state
  # go stale: a charger unplugged after such a resume still reads as online, and
  # the closed lid on battery no longer suspends. The patch resets the PPM by
  # polling, as ucsi_init() does, tries once more, then checks every port again,
  # since port changes made during sleep can be lost. It is written for 6.18;
  # mainline has rewritten this function since (a2463e239443, retries only).
  # https://github.com/FrameworkComputer/SoftwareFirmwareIssueTracker/issues/286
  linuxKernel = prev.linuxKernel // {
    kernels = recurseIntoAttrs (
      prev.linuxKernel.kernels.extend (
        _kernelsFinal: kernelsPrev: {
          linux_6_18 = kernelsPrev.linux_6_18.override (prevArgs: {
            kernelPatches = prevArgs.kernelPatches ++ [
              {
                name = "ucsi-reset-ppm-on-resume-failure";
                patch = ./0001-usb-typec-ucsi-reset-the-ppm-when-resume-fails.patch;
              }
            ];
          });
        }
      )
    );
  };
}
