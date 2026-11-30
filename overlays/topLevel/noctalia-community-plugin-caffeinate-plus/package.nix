{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-caffeinate-plus" { } ''
  cp -r ${noctalia-dev-community-plugins}/caffeinate-plus $out
''
