{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-nix-search" { } ''
  cp -r ${noctalia-dev-community-plugins}/nix-search $out
''
