{
  lib,
  runCommand,
}:
let

  name = baseNameOf ./.;

in
# User pictures, one file per user. Each is square and 512 pixels wide:
# Noctalia and its greeter crop to the centre square, and AccountsService
# refuses a file over 1 MiB.
runCommand name
  {
    src = lib.fileset.toSource {
      root = ./.;
      fileset = lib.fileset.fileFilter (file: file.hasExt "png") ./.;
    };
  }
  ''
    install -D -m 444 -t $out/share/pixmaps/faces/theonecfg $src/*.png
  ''
