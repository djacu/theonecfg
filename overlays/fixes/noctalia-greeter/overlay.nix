_final: prev:
let

  inherit (prev.noctalia-greeter)
    version
    ;

in
{
  noctalia-greeter =
    if version != "1.7.1" then
      throw "overlays/fixes/noctalia-greeter: noctalia-greeter ${version}: delete each patch this release carries; check the rest still apply and update this version"
    else
      prev.noctalia-greeter.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          # [appearance.wallpapers.<key>] matched only exact connector names,
          # which change with the port, dock or KVM a monitor is on. The patch
          # also accepts a stable identifier (make, model, serial), as the
          # greeter's [output] settings do. Not proposed upstream yet.
          ./wallpaper-output-identifier-keys.patch
          # The login panel was fixed at the centre of each monitor, where
          # the wallpaper has the NixOS logo. The patch adds
          # [appearance].panel_horizontal_position and
          # panel_vertical_position, the panel's centre as a fraction of the
          # monitor's width and height. It applies on top of the patch above.
          # Not proposed upstream yet.
          ./login-panel-position.patch
          # A monitor behind a dock or KVM is described as
          # "make model serial (DP-1 via DP)". The greeter only knew the
          # "(DP-1)" form, so its login screen could not tell which monitor
          # an identifier names and gave it the default wallpaper. The patch
          # also accepts the "via" form. Not proposed upstream yet.
          ./output-identifier-subconnector.patch
        ];
      });
}
