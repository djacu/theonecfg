{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-sharednd" { } ''
  cp -r ${noctalia-dev-community-plugins}/sharednd $out
''
