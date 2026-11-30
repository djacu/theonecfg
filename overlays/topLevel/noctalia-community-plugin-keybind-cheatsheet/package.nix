{ applyPatches, noctalia-dev-community-plugins }:

applyPatches {
  name = "noctalia-community-plugin-keybind-cheatsheet";
  src = "${noctalia-dev-community-plugins}/keybind-cheatsheet";
  # Drops binds that a later bind of the same key replaces; see the patch
  # header.
  patches = [ ./effective-niri-binds.patch ];
}
