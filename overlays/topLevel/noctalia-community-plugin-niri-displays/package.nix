{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-niri-displays" { } ''
  cp -r ${noctalia-dev-community-plugins}/niri-displays $out
''
