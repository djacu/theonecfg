_final: prev:
let

  inherit (prev.fprintd)
    version
    ;

in
{
  fprintd =
    if version != "1.94.5" then
      throw "overlays/fixes/fprintd: fprintd ${version}: delete each patch this release carries; check the rest still apply and update this version"
    else
      prev.fprintd.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          # With the lid closed (docked), pam_fprintd still waited for a finger
          # on the reader under the lid until it timed out before sudo or
          # polkit asked for the password. The patch skips fingerprint
          # authentication when logind reports the lid closed, unless the
          # module gets "ignore-lid". Code and man page of
          # https://gitlab.freedesktop.org/libfprint/fprintd/-/merge_requests/256
          # (open); its test changes need test code newer than 1.94.5.
          # pkgs.theonecfgNixosTests.fprintd-lid exercises it.
          ./pam-skip-fingerprint-when-lid-closed.patch
        ];
      });
}
