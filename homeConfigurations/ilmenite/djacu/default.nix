inputs: {
  system = "x86_64-linux";
  release = rec {
    number = "unstable";
    nixpkgs = inputs."nixpkgs-${number}";
    home-manager = inputs."home-manager-${number}";
  };
  modules = [
    {

      home.stateVersion = "26.05";

      theonecfg.users.djacu.enable = true;

      theonecfg.users.djacu.profiles.common.enable = true;
      theonecfg.users.djacu.profiles.desktop.enable = true;
      theonecfg.users.djacu.profiles.developer.enable = true;

      theonecfg.programs.niri.enable = true;
      theonecfg.programs.noctalia.enable = true;
      theonecfg.programs.luciole.enable = true;

      # Per-monitor settings. External monitors are matched by manufacturer,
      # model and serial so they follow the monitor across ports; the laptop
      # panel has no serial and is matched by its connector. The names are as
      # `niri msg outputs` reports them (Samsung checked 2026-11-25, Dells
      # 2026-11-27).
      wayland.windowManager.niri.extraConfig = ''
        output "eDP-1" {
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
  ];
}
