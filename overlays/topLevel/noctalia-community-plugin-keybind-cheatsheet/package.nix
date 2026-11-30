{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-keybind-cheatsheet" { } ''
  cp -r ${noctalia-dev-community-plugins}/keybind-cheatsheet $out
''
