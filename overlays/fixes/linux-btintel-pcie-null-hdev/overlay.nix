_final: prev:
let

  inherit (prev.lib.attrsets)
    recurseIntoAttrs
    ;

in
{
  # btintel_pcie requests its interrupts before probe allocates the hci
  # device. On ilmenite (Framework Laptop 13 Pro, Intel Core Ultra Series 3) a
  # GP1 interrupt arrived in that window on one module load in 175: the debug
  # register dump dereferenced NULL, the IRQ thread died, and the failed
  # probe's cleanup then waited on that thread forever, so modprobe could not
  # be killed and no suspend worked until a reboot. The patch makes the dump
  # return when there is no hci device yet. It is the v2 posted to
  # linux-bluetooth on 2026-10-13, rebased onto 6.18 and not merged anywhere
  # as of 2026-11-29. Drop it once the pinned kernel has it.
  # https://lore.kernel.org/linux-bluetooth/20261013125241.1230408-1-an.wu@canonical.com/
  linuxKernel = prev.linuxKernel // {
    kernels = recurseIntoAttrs (
      prev.linuxKernel.kernels.extend (
        _kernelsFinal: kernelsPrev: {
          linux_6_18 = kernelsPrev.linux_6_18.override (prevArgs: {
            kernelPatches = prevArgs.kernelPatches ++ [
              {
                name = "btintel-pcie-guard-debug-dump-before-hdev-setup";
                patch = ./0001-bluetooth-btintel_pcie-guard-debug-dump-before-hdev-setup.patch;
              }
            ];
          });
        }
      )
    );
  };
}
