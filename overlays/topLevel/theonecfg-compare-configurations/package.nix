{
  diffutils,
  gitMinimal,
  lib,
  makeWrapper,
  nix,
  nix-diff-rs,
  nix-eval-jobs,
  python3,
  stdenv,
}:
let

  inherit (lib.filesystem)
    baseNameOf
    ;

  inherit (lib.strings)
    makeBinPath
    ;

  name = baseNameOf ./.;

in
stdenv.mkDerivation {

  inherit name;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./compare_configurations.py
      ./test_compare_configurations.py
    ];
  };

  nativeBuildInputs = [
    makeWrapper
  ];

  buildInputs = [
    python3
  ];

  dontConfigure = true;
  dontBuild = true;

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    python3 -m unittest
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -D -m 755 compare_configurations.py $out/bin/${name}
    substituteInPlace $out/bin/${name} \
      --replace-fail '@system@' '${stdenv.hostPlatform.system}'
    wrapProgram $out/bin/${name} \
      --prefix PATH : ${
        makeBinPath [
          diffutils
          gitMinimal
          nix
          nix-diff-rs
          nix-eval-jobs
        ]
      }
    runHook postInstall
  '';

  meta = {
    description = "Compare what two git revisions of theonecfg build";
    mainProgram = name;
  };

}
