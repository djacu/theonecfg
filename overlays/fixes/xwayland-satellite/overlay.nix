_final: prev:
let

  inherit (prev.xwayland-satellite)
    version
    ;

in
{
  xwayland-satellite =
    if version != "0.8.3" then
      throw "overlays/fixes/xwayland-satellite: xwayland-satellite ${version}: delete the patch if this release carries it; else check it still applies and update this version"
    else
      prev.xwayland-satellite.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          # A new toplevel got the window's WM_NORMAL_HINTS size limits in X11
          # pixels where the compositor expects logical pixels. For a
          # fixed-size window on a screen scaled 1.7, niri then asked for a
          # size 1.7 times too big on every opening before asking for the
          # real one. UniFi Endpoint sometimes kept the too-big width, and its
          # window grew by that factor each time until the program was
          # restarted. The patch sets the limits with the function that a
          # later change of the hints already goes through, which divides by
          # the surface's scale. Upstream's review asked for a splash
          # window's fixed size to go through it as well.
          ./scale-size-limits-of-a-new-toplevel.patch
        ];
      });
}
