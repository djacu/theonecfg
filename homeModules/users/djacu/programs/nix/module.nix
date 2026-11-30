{
  config,
  lib,
  pkgs,
  ...
}:
let

  cfg = config.theonecfg.users.djacu;

  # The store path of the nixpkgs input. Interpolating pkgs.path would copy
  # nixpkgs into the store again, and toString would drop the string context
  # that keeps the source in the home's closure.
  nixpkgsPath = builtins.path {
    path = pkgs.path;
    name = "source";
  };

in
{

  options.theonecfg.users.djacu.programs.nix.enable = lib.mkEnableOption "djacu nix config";

  config = lib.mkIf (cfg.enable && cfg.programs.nix.enable) {
    nix = {
      package = pkgs.nix;
      registry.nixpkgs.to = {
        type = "path";
        path = nixpkgsPath;
      };
      settings = {
        nix-path = [ "nixpkgs=${nixpkgsPath}" ];
        experimental-features = [
          "nix-command"
          "flakes"
        ];

        substituters = [
          "https://cache.nixos.org"
        ];
        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
        ];
      };
    };
  };

}
