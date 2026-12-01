{
  lib,
  runCommand,
}:
let

  name = baseNameOf ./.;

in
# The Nord NixOS wallpaper, one file per screen: Noctalia and its greeter
# draw an SVG once, at the size it declares, so each file is made for one
# screen's pixels.
runCommand name
  {
    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.fileFilter (file: file.hasExt "svg") ./.;
    };
  }
  ''
    install -D -m 444 -t $out/share/backgrounds/theonecfg $src/*.svg
  ''
