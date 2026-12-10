{ pkgs, ... }:
let

  wallpapers = "${pkgs.theonecfg-wallpapers}/share/backgrounds/theonecfg";

in
{

  home.stateVersion = "26.05";

  theonecfg.users.djacu.enable = true;

  theonecfg.users.djacu.profiles.common.enable = true;
  theonecfg.users.djacu.profiles.desktop.enable = true;
  theonecfg.users.djacu.profiles.developer.enable = true;

  theonecfg.programs.niri.enable = true;
  theonecfg.programs.noctalia.enable = true;
  theonecfg.programs.luciole.enable = true;

  theonecfg.programs.claude.reviewGate.enable = true;

  # Noctalia draws an SVG once, at the size it declares, so each file is
  # made for one screen's pixels. A wallpaper picked in Noctalia's panel
  # goes to settings.toml and wins over these.
  programs.noctalia.settings.wallpaper = {
    # eDP-1, and any screen without a file of its own: once any path is
    # set, Noctalia drops its bundled wallpaper, so those would get none.
    default.path = "${wallpapers}/wallpaper-2880x1920.svg";
    # Keyed by serial (patched in overlays/fixes/noctalia) so each file
    # follows its monitor across ports, docks and the KVM.
    monitors = {
      HNTY301614.path = "${wallpapers}/wallpaper-7680x2160.svg"; # Samsung Odyssey G95NC
      "4K8X788B12UL".path = "${wallpapers}/wallpaper-3840x2160.svg"; # Dell U2718Q, main
      "4K8X788B1UUL".path = "${wallpapers}/wallpaper-2160x3840.svg"; # Dell U2718Q, portrait
    };
  };

  # Per-monitor settings. Monitors are matched by manufacturer, model and
  # serial, so the external ones follow the monitor across ports; the laptop
  # panel has no serial, which niri calls "Unknown". The names are as
  # `niri msg outputs` reports them (Samsung checked 2026-11-25, Dells
  # 2026-11-27, laptop panel 2026-12-01).
  wayland.windowManager.niri.extraConfig = ''
    output "China Star Optoelectronics Technology Co., Ltd MND508ZB1-1 Unknown" {
        scale 1.7
        layout {
            preset-column-widths {
                proportion 0.5
                proportion 0.66667
                proportion 1.0
            }
        }
    }

    output "Samsung Electric Company Odyssey G95NC HNTY301614" {
        scale 1.0
        layout {
            preset-column-widths {
                proportion 0.25
                proportion 0.33333
                proportion 0.5
            }
        }
    }

    // Home desk: two Dells, centres level. This one is the main screen.
    output "Dell Inc. DELL U2718Q 4K8X788B12UL" {
        scale 1.5
        position x=1440 y=560
        focus-at-startup
    }

    // Left of the main screen, turned counter-clockwise into portrait;
    // "270" turns the picture back clockwise.
    output "Dell Inc. DELL U2718Q 4K8X788B1UUL" {
        scale 1.5
        transform "270"
        position x=0 y=0
    }
  '';

}
