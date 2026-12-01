{ applyPatches, noctalia-dev-community-plugins }:

applyPatches {
  name = "noctalia-community-plugin-nix-search";
  src = "${noctalia-dev-community-plugins}/nix-search";
  # Lets the index rebuild after a refresh was killed part-way; see the
  # patch header.
  patches = [ ./live-refresh-lock.patch ];
}
