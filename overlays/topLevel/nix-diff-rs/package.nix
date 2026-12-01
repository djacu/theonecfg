{
  lib,
  fetchFromGitHub,
  nix,
  rustPlatform,
}:

rustPlatform.buildRustPackage {
  pname = "nix-diff-rs";
  version = "0.1.0-unstable-2026-09-12";

  src = fetchFromGitHub {
    owner = "Mic92";
    repo = "nix-diff-rs";
    rev = "a8c9a1b679bf412f5a9d3707cdb41dba20938c23";
    hash = "sha256-+cc2D67WrpBHagcqLqVEbkFk8mvZaIAW3NUM1JWqeqE=";
  };

  patches = [
    # Without this, two derivations that differ only in structured attributes
    # (`__structuredAttrs = true`) are reported as identical.
    ./structured-attrs.patch
  ];

  cargoHash = "sha256-DPHxOPBllnO6fyIRRElPo8WgZEWXL2Dq7qR4ePxiaH4=";

  # The tests instantiate their fixtures in a temporary store.
  nativeCheckInputs = [ nix ];

  meta = {
    description = "Explain why two Nix derivations differ";
    homepage = "https://github.com/Mic92/nix-diff-rs";
    license = lib.licenses.bsd3;
    mainProgram = "nix-diff";
  };
}
