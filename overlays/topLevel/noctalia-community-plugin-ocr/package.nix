{ runCommand, noctalia-dev-community-plugins }:

runCommand "noctalia-community-plugin-ocr" { } ''
  cp -r ${noctalia-dev-community-plugins}/ocr $out
''
