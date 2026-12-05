inputs: {
  default =
    {
      lib,
      ...
    }:
    let

      inherit (lib.filesystem)
        listFilesRecursive
        ;

      inherit (lib.lists)
        filter
        ;

      inherit (lib.strings)
        hasSuffix
        ;

    in
    {
      imports = [
        inputs.disko.nixosModules.default
        inputs.impermanence.nixosModules.impermanence
        inputs.sops-nix.nixosModules.sops
      ]
      ++ filter (hasSuffix "module.nix") (listFilesRecursive ./.);
    };
}
