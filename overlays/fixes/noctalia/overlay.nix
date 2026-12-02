_final: prev:
let

  inherit (prev.noctalia)
    version
    ;

in
{
  noctalia =
    if version != "5.6.0" then
      throw "overlays/fixes/noctalia: noctalia ${version}: delete each patch this release carries; check the rest still apply and update this version"
    else
      prev.noctalia.overrideAttrs (old: {
        patches = (old.patches or [ ]) ++ [
          # kitty's theme hook touched kitty.conf before reading it. A
          # home-manager kitty.conf is a read-only symlink into the Nix store,
          # so the hook failed there and never reloaded kitty. The patch
          # creates kitty.conf only when it is missing:
          # https://github.com/noctalia-dev/noctalia/pull/5566
          ./kitty-do-not-touch-existing-config.patch
          # [wallpaper.monitors.<key>] matched only exact connector names,
          # which change with the port, dock or KVM a monitor is on. The patch
          # also accepts a monitor selector such as its serial, matched like
          # bar overrides. Not proposed upstream yet.
          ./wallpaper-monitor-selector-keys.patch
          # [shell].avatar_path reached AccountsService, where the greeter
          # reads the avatar, only when the picture was picked in the UI.
          # The patch also sends a path set in the config file, at startup
          # and when the setting changes:
          # https://github.com/noctalia-dev/noctalia/pull/5612
          ./apply-avatar-path-at-startup.patch
        ];
      });
}
