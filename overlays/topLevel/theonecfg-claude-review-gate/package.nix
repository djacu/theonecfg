{
  lib,
  makeWrapper,
  python3,
  stdenv,
}:
let

  inherit (lib.filesystem)
    baseNameOf
    ;

  name = baseNameOf ./.;

in
stdenv.mkDerivation {

  inherit name;

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./plugin
      ./review_gate.py
      ./test_review_gate.py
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

  # The program finds its prompts beside itself, so the two are installed side by side.
  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/review-gate
    cp -r review_gate.py plugin $out/share/review-gate/
    makeWrapper ${python3.interpreter} $out/bin/review-gate \
      --add-flags $out/share/review-gate/review_gate.py
    substituteInPlace $out/share/review-gate/plugin/hooks/hooks.json \
      --replace-fail '@review-gate@' "$out/bin/review-gate"
    runHook postInstall
  '';

  meta = {
    description = "Claude Code plugin that has online posts and documents reviewed by clean reviewer processes";
    mainProgram = "review-gate";
  };

}
