_final: prev:
let

  inherit (prev.lib.attrsets)
    recurseIntoAttrs
    ;

in
{
  # With wakeup enabled on a root hub, the xHCI driver also wakes the system
  # when any attached device disconnects. The built-in webcam of ilmenite
  # (Framework Laptop 13 Pro, Intel Core Ultra Series 3) drops off USB in every
  # s2idle, so arming the root hub, which wake on plugging in needs, ended each
  # suspend at once. The patch leaves wake on disconnect off for built-in
  # (hard-wired) devices. Mainline (7.4-rc4) still has the same code.
  linuxKernel = prev.linuxKernel // {
    kernels = recurseIntoAttrs (
      prev.linuxKernel.kernels.extend (
        _kernelsFinal: kernelsPrev: {
          linux_6_18 = kernelsPrev.linux_6_18.override (prevArgs: {
            kernelPatches = prevArgs.kernelPatches ++ [
              {
                name = "xhci-no-wake-on-built-in-disconnect";
                patch = ./0001-usb-xhci-don-t-wake-on-disconnect-of-built-in-devices.patch;
              }
            ];
          });
        }
      )
    );
  };
}
