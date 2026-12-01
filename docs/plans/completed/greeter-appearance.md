# Plan: make the greeter look and lay out like the session

**Status:** Completed 2026-12-01 and checked at the work desk; the check at the home desk is still open. What was built differently from the first design is listed under "As built".
**Started:** 2026-12-01
**Owner:** djacu
**Branch:** `djacu/greeter-appearance`

## Summary

The login screen on ilmenite uses the greeter's default colours and
wallpaper, places the monitors in connector order and does not turn the
portrait monitor. Give it the session's Nord colours, each monitor's own
wallpaper, and the session's arrangement, rotation and scale, all declared
in the system configuration. Also match the laptop panel by its name in the
niri configuration, like the other monitors.

## Why

The niri tuning list has "give the greeter the shell's wallpaper and
colours" as an open item. The shell uses Noctalia's built-in Nord palette,
dark, and one wallpaper per monitor, made for that monitor's pixels. The
owner asked for the arrangement and rotation as well, for per-monitor
wallpapers by a patch to the greeter, and for the niri output block that
names `eDP-1` to be fixed.

## Goals

1. The greeter uses the Nord colours.
1. Each monitor shows its own wallpaper at the greeter: the laptop panel,
   the Samsung at the work desk and the two Dells at the home desk.
1. At the home desk the greeter has the Dells where the session has them,
   with the left one turned into portrait.
1. Nothing is kept in mutable state: the look comes from the system
   configuration alone.
1. No monitor is identified by a connector name, in the greeter's settings
   or in the niri configuration.

## Non-goals

- The avatar. It is a separate item on the tuning list.
- `noctalia msg greeter-sync`. See Approaches.

## Approaches

For the colours and wallpaper:

1. Declare them in `services.displayManager.noctalia-greeter.settings`.
   Chosen by the owner. The greeter (1.7.1) has a built-in scheme named
   `Nord` with the same dark colour values as the shell's, so no palette
   has to be copied. Cost: the name "Nord" is in two places, the shell's
   home module and the greeter's settings.
1. `noctalia msg greeter-sync` with auto-sync and a polkit rule that lets
   it run without a password. Not chosen: auto-sync runs only when the
   shell's wallpaper, colours, theme mode or font change, and it records
   the monitor layout, rotation and scale by connector name as they were at
   that moment. It copies the per-monitor wallpaper keys as they are, and
   ours are serial numbers, which the greeter does not match. Its state
   lives in `/var/lib/noctalia-greeter`.

For the wallpaper files, which the home module and now the system need:

1. Move the four files into a package used by both. Chosen by the owner.
1. Refer from the NixOS module to the files in the home module's
   directory. Not chosen.

For per-monitor wallpapers at the greeter:

1. Patch the greeter so a key of `[appearance.wallpapers.<key>]` may be a
   stable identifier (manufacturer, model, serial), as the keys of its
   `[output]` settings already may. Chosen by the owner. The greeter's
   documentation says these keys "continue to use connector names", and its
   main branch is the same as 1.7.1 here.
1. Keys by connector name. Not possible here: the two Dells swap `DP-1` and
   `DP-2` between reconnects, and `DP-1` is the Samsung at the work desk.

## Design

### Wallpaper package

`pkgs.theonecfg-wallpapers` in `overlays/topLevel/theonecfg-wallpapers/`
holds the four SVG files, moved from `homeModules/programs/noctalia/` with
their names unchanged, and installs them to
`$out/share/backgrounds/theonecfg/`. The Noctalia home module takes its
four paths from the package.

### Colours and default wallpaper

In `nixosModules/desktops/niri/module.nix`, next to the greeter's cursor
theme:

```nix
settings.appearance = {
  scheme = "Nord";
  wallpaper.path = "${pkgs.theonecfg-wallpapers}/share/backgrounds/theonecfg/wallpaper-2880x1920.svg";
};
```

This is the laptop's wallpaper. It is also what a monitor with no entry of
its own gets, as in the shell.

### Greeter patch

`overlays/fixes/noctalia-greeter/`, in the form of `overlays/fixes/noctalia/`:
an `overlay.nix` that adds one patch and throws when the greeter's version
is no longer 1.7.1.

The patch changes the wallpaper lookup for an output: an entry whose key is
the output's connector name wins, as today. Otherwise the first entry, in
key order, whose key matches the output by the greeter's existing rule for
identifiers (`greeter_output_identifier_matches`) is used. Otherwise the
default wallpaper. The patch has a unit test for the lookup and changes the
three places in `docs/user/` that describe the keys.

It is written test-first in a clone at `~/dev/noctalia-dev/noctalia-greeter`
on a branch from upstream's main, and carried here as a patch for 1.7.1.
Whether to open a pull request upstream is the owner's decision after it
works on the hardware; a tracking issue in this repo is drafted either way.

### Arrangement, rotation, scale and per-monitor wallpapers

Host knowledge, so in `nixosConfigurations/ilmenite/default.nix`:

```nix
services.displayManager.noctalia-greeter.settings = {
  output = {
    # An entry ends with ";": a list without one is split at spaces.
    layout = "Dell Inc. DELL U2718Q 4K8X788B12UL:1440,560; Dell Inc. DELL U2718Q 4K8X788B1UUL:0,0;";
    transforms = "Dell Inc. DELL U2718Q 4K8X788B1UUL:270;";
    scales = "Dell Inc. DELL U2718Q 4K8X788B12UL:1.5; Dell Inc. DELL U2718Q 4K8X788B1UUL:1.5; China Star Optoelectronics Technology Co., Ltd MND508ZB1-1:1.7;";
  };
  appearance.wallpapers = {
    "Samsung Electric Company Odyssey G95NC HNTY301614".path = ".../wallpaper-7680x2160.svg";
    "Dell Inc. DELL U2718Q 4K8X788B12UL".path = ".../wallpaper-3840x2160.svg";
    "Dell Inc. DELL U2718Q 4K8X788B1UUL".path = ".../wallpaper-2160x3840.svg";
  };
};
```

The values are the ones in the niri output blocks of
`homeConfigurations/ilmenite/djacu/default.nix`. Two things here are the
builder's call, not asked for:

- The laptop panel gets scale 1.7, as in the session. The greeter draws it
  at scale 2 today (its log on 2026-11-30).
- The Samsung gets no scale entry. This was wrong; see "As built".

The identifiers are the names `niri msg outputs` reports. The greeter's
compositor builds its own from the same EDID fields ("make model serial"),
but the strings it produces can only be seen by their effect at the login
screen, so they are confirmed there. The laptop panel has no serial; the
greeter accepts "make model" for it.

### niri: the laptop panel by name

In `homeConfigurations/ilmenite/djacu/default.nix` the block
`output "eDP-1"` becomes
`output "China Star Optoelectronics Technology Co., Ltd MND508ZB1-1 Unknown"`,
and the comment that says the panel is matched by its connector goes. niri
matches "make model serial" with `Unknown` for a missing part (checked in
the source of niri 26.04, `niri-config/src/output.rs`).

### Login panel position (added 2026-12-01)

Found at the hardware check: the greeter draws its login panel at the
centre of each monitor, where the wallpaper has the NixOS logo. The
position is fixed in the greeter's code (1.7.1 and main); the clock, the
power buttons and the scheme selector have position settings, the panel
has none. The owner asked for a patch that puts the panel between the
NixOS logo and the Noctalia logo at the bottom centre.

A second patch in `overlays/fixes/noctalia-greeter/` adds two settings, as
the owner chose: `[appearance].panel_horizontal_position` and
`[appearance].panel_vertical_position`. Each says where the centre of the
login panel sits, as a fraction of the monitor's width from the left or of
its height from the top. The default `0.5` for both is today's centre. The
panel is kept on the monitor: a value that would push it past the margin at
an edge is limited there. A value that is not a number from 0 to 1 is
ignored with a warning, as the greeter does for its other settings. The
clock's default position is "above the panel", so it moves with it.

A named position, as `power_buttons_position` has, was not chosen: "between
the centre and the bottom" is not one of a fixed set of anchors, and the
right place depends on the wallpaper.

The patch has a unit test for the position arithmetic, and changes the
configuration page and the example file. In the clone it is a second
commit on top of the first, on its own branch, because both touch the same
places in `meson.build`; for a pull request it would be moved onto main.

The niri NixOS module sets the vertical value next to the wallpaper it
belongs with; the horizontal one keeps its default. It starts at `0.78`,
which by the sizes in the greeter's code puts the clock and the panel in
the middle of the gap between the two logos on the laptop panel, the
tightest screen, and is tuned at the login screen, on the laptop
panel and the Samsung. If the clock then sits on the NixOS logo on the
laptop panel, either the value goes up or the clock gets a place of its
own with the existing `[clock].position`; the owner decides at the check.

### Commits

1. `docs/plans`: this design.
1. `theonecfg-wallpapers: init`, with the home module's four paths.
1. `nixosModules.theonecfg.desktops.niri`: the greeter's scheme and
   default wallpaper.
1. `overlays/fixes/noctalia-greeter`: the patch.
1. `nixosConfigurations.ilmenite`: the greeter's arrangement, rotation and
   scale.
1. `nixosConfigurations.ilmenite`: the greeter's per-monitor wallpapers.
1. `homeConfigurations.ilmenite-djacu`: the laptop panel by name.
1. `docs/plans`: the login panel position, added to this design.
1. `overlays/fixes/noctalia-greeter`: the second patch.
1. `nixosModules.theonecfg.desktops.niri`: the login panel's position.
1. `docs/plans`: completion.

## Verification

1. In the clone: the new unit test fails before the change and passes
   after it, and the greeter's own test suite and format check pass.
1. `nix build .#noctalia-greeter` passes with the patch.
1. The ilmenite system builds, and the `greeter.toml` it links holds the
   settings above.
1. The ilmenite home builds; niri's configuration is validated in that
   build.
1. `nix run .#theonecfg-compare-configurations -- main HEAD` shows the new
   package job, the greeter package as changed, and as changed
   configurations only the ilmenite system and the ilmenite home.
1. `nix fmt -- --ci` and `nix flake check` pass.
1. On the hardware at the work desk, after the owner's `nixos-rebuild switch`, `home-manager switch` and a logout:
   - the greeter shows the Nord colours;
   - the Samsung shows the 7680x2160 wallpaper with the whole logo, which
     also shows that an identifier in niri's form matches at the greeter;
   - with the lid open, the laptop panel shows its wallpaper at scale 1.7;
   - in the session, the shell's wallpapers are as before and
     `niri msg outputs` reports scale 1.7 for the laptop panel.
1. At the home desk, when next there: the Dells are arranged as in the
   session, the left one is in portrait the right way up, and each shows
   its own wallpaper.

## As built

- The greeter's host settings are in a file of their own,
  `nixosConfigurations/ilmenite/greeter.nix`, which holds the four monitor
  names once.
- The login panel's position has two settings, one for each direction, as
  the owner chose. The niri module sets the vertical one to `0.78`.
- The Samsung has a scale entry of 1. Without one the greeter works a
  scale out from the monitor's size, 1.44 for the Samsung. The design said
  it already drew the Samsung at scale 1; that came from a log line that
  reports the output's integer scale as first announced, not the scale the
  greeter applies.
- A third patch was needed. A monitor behind a dock is described to the
  login screen as "make model serial (DP-1 via DP)", and the greeter's code
  for deriving a monitor's identifier knew only the "(DP-1)" ending. The
  login screen therefore did not match the Samsung's wallpaper key and
  showed the laptop's wallpaper stretched over it, which looked blurred.
  The scale and layout settings were not affected: they are matched in the
  greeter's compositor, which has the serial as a field of its own. The
  patch is a fix to upstream's code and stands on upstream's main branch by
  itself.
- The nixpkgs package does not run the greeter's tests. The new and
  changed tests were run in the clone, with the build inputs of this
  repo's package.

## Results

Run on 2026-12-01 on ilmenite, at the work desk (Samsung Odyssey G95NC
behind an Anker Thunderbolt dock).

- Verification 1: each of the three patches had a test that failed before
  the change and passed after it. The greeter's suite passed on each
  branch: 23 tests with the wallpaper key and panel position patches, 21
  with the identifier fix on main. The changed source files pass
  `clang-format` 21.1.8 from this repo's pin; upstream's own code does not
  pass that version everywhere, so its pinned version may differ.
- Verifications 2 to 4 and 6: pass.
- Verification 5: 39 jobs the same, `packages.theonecfg-wallpapers` new,
  and the ilmenite system and the ilmenite home the only changed jobs. The
  greeter is not a job of its own.
- Verification 7, by the owner over four boots: Nord colours; the laptop
  panel with its wallpaper at scale 1.7; the shell's wallpapers unchanged
  and `niri msg outputs` with scale 1.7 for the laptop panel; the login
  panel between the two logos at `0.78`. The Samsung's own wallpaper,
  sharp, only with the third patch: the first check passed on the laptop's
  wallpaper stretched over the Samsung, whose logo is also whole.
- Verification 8, the home desk: not done. The two Dells are behind a KVM,
  so the third patch is likely needed for them as well.
