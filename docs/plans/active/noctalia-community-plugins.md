# Plan: Noctalia community plugins

**Status:** Design approved 2026-11-29; implementation in progress
**Started:** 2026-11-29
**Owner:** djacu
**Branch:** `djacu/noctalia-community-plugins`

## Summary

Add six plugins from `noctalia-dev/community-plugins` to the Noctalia home
module, pinned and enabled the same way the official plugins are. The bar is
not touched: every plugin is reached by a key, the launcher, or runs headless.

| Plugin id                    | Flag under `theonecfg.programs.noctalia.plugins` | Reached by                        |
| ---------------------------- | ------------------------------------------------ | --------------------------------- |
| `kenn/keybind-cheatsheet`    | `keybindCheatsheet`                              | `Mod+Shift+Slash`                 |
| `whyoolw/sharednd`           | `shareDnd`                                       | headless                          |
| `raycursive/niri-displays`   | `niriDisplays`                                   | `Mod+Alt+D`                       |
| `rylos/usb-manager`          | `usbManager`                                     | `Mod+Alt+U`                       |
| `jonfriesen/caffeinate-plus` | `caffeinatePlus`                                 | `Mod+P` toggle, `Mod+Alt+P` panel |
| `knyrps/nix-search`          | `nixSearch`                                      | `/nix` in the launcher            |

## Decisions

- Source pinned at `506ee45438a4169e7c8881fa61f93d7b7dcdd89d` (2026-11-29).
  The six plugins declare `plugin_api` 3 to 43, and Noctalia 5.6.0 accepts
  3 to 56. All six were read at that commit before pinning.
- Considered and rejected: adding the community repo as a git source in
  Noctalia (unpinned, pulled every 6 hours), and declaring the bar in Nix to
  place the plugins' widgets (only the dropped OCR plugin needed it).
- `Mod+Shift+Slash` replaces niri's own hotkey overlay. niri's "Important
  Hotkeys" pop-up at startup is left as it is.
- `Mod+P` moves from Noctalia's built-in `caffeine-toggle` to the plugin's
  toggle. niri includes are positional and the plugin bind files are included
  before the niri module's `binds` block, so this one file is included with
  `mkAfter`. The niri module keeps its own `Mod+P` as the binding when the
  plugin is off. Rejected: removing the niri module's bind when the plugin is
  on, which would make the niri module read a Noctalia plugin option.
- nix-search's "nix shell nixpkgs#x" action is left as upstream. The registry
  points `nixpkgs` at this flake's pin, without the overlays. Its search index
  is nix-search-tv's own download of the latest unstable channels, which it
  does not let us change.
- `services.udisks2.enable` cannot be set from the home module (standalone
  home-manager). It moves to its own commented line beside the NixOS-side
  Noctalia block in `nixosModules/desktops/niri/module.nix`.
- The cheatsheet listed every bind it read, so a key rebound after niri's
  default config showed twice (19 keys here). The package carries
  `effective-niri-binds.patch`, which keeps the bind niri uses. Rejected:
  stripping the replaced defaults from niri's default config at build time,
  and hiding rows by hand in the panel. The patch is meant for a PR against
  `noctalia-dev/community-plugins`, where the plugin is developed now; the
  author's own repository stopped at 0.2.6.
- Not included: the OCR plugin (its key needs a bar widget), any bar change.

## Tasks

- [x] 1. Packages: `overlays/topLevel/noctalia-dev-community-plugins/package.nix`
  (the pinned source) and one `noctalia-community-plugin-<dir>/package.nix`
  per plugin, each copying one directory, like the official ones.
  Check: each builds, its `plugin.toml` carries the id above, and
  `noctalia plugins lint` passes on it.
- [x] 2. Home module `homeModules/programs/noctalia/module.nix`: six flags,
  default on, and one `mkIf` block each with its source, enabled id, tools
  and keys. Tools: `nix-search-tv`, `fzf`, `xdg-utils` for nix-search;
  `udisks`, `glib` (gdbus), `xdg-utils` for usb-manager.
  Check: `homeConfigurations.ilmenite-djacu` builds; the generated
  `config.toml` passes `noctalia config validate` and lists six new sources
  and ids; the generated niri config passes `niri validate` and has the
  caffeinate-plus include after the `binds` block; the home profile has
  `gdbus`, `fzf`, `nix-search-tv`.
- [x] 3. NixOS niri module: move the udisks2 line and comment it.
  Check: ilmenite's system derivation is unchanged against `main`.
- [x] 4. `nix fmt`, then the `formatting` check.
- [x] 6. Cheatsheet patch. Checked offline with the plugin's mock host and
  luau: against the generated niri config, 151 rows become 132 and the 19
  dropped are the replaced binds; the plugin's niri self-test case counts 7
  of 5 with the new fixtures and the old service, 5 of 5 with the patch.
  Not checked offline: Noctalia's per-callback CPU budget.
- [ ] 5. After a switch on ilmenite, in the live session: each key opens its
  panel, `/nix` returns results, a screencast turns Do Not Disturb on, the
  cheatsheet lists the binds from every included file.
