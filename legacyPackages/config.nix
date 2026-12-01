# The nixpkgs config of the package set that every host and home uses.
# hydra-jobs/common.nix imports it too. A newly used unfree package is added
# here by name.
{
  # By default, Nixpkgs allows aliases. Setting them to false allows us
  # to detect breakages sooner rather than later.
  allowAliases = false;

  allowUnfreePackages = [
    # nixosModules/hardware/nvidia-1080ti
    "nvidia-kernel-modules"
    "nvidia-settings"
    "nvidia-x11"

    # homeModules/programs/claude
    "claude-code"

    # homeModules/packages/messaging
    "discord"
    "discord-unwrapped"
    "slack"

    # overlays/topLevel/winplot
    "winplot"
  ];
}
