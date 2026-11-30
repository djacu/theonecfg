{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-usb-manager" { } ''
  cp -r ${noctalia-dev-community-plugins}/usb-manager $out
''
