{
  lib,
  fetchurl,
  writeShellApplication,
  wineWow64Packages,
}:
let
  # Version 1.55, the last release. The author's site at math.exeter.edu is
  # gone; this mirror serves the same file as the Wayback Machine's copy of
  # the original wp32z.exe archive.
  exe = fetchurl {
    url = "https://cs.hofstra.edu/winplot/winplot.exe";
    hash = "sha256-LXHQt+PYrIze0KMZtu+oNlFILgnDoWPk6XIu/J3D3o0=";
  };
in
writeShellApplication {
  name = "winplot";
  runtimeInputs = [ wineWow64Packages.stable ];
  text = ''
    export WINEPREFIX="''${WINEPREFIX:-''${XDG_DATA_HOME:-$HOME/.local/share}/winplot}"
    # Winplot needs neither .NET nor an HTML engine. Without this, creating
    # the prefix stops at a dialog offering to install Wine Mono.
    export WINEDLLOVERRIDES="mscoree,mshtml="
    exec wine ${exe} "$@"
  '';
  meta = {
    description = "General-purpose plotting utility for curves and surfaces, run under Wine";
    homepage = "https://cs.hofstra.edu/winplot/";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    # The author's site said "The programs may be freely distributed" and
    # asked only that they not be sold. No source was published.
    license = lib.licenses.unfreeRedistributable;
    platforms = [ "x86_64-linux" ];
  };
}
