# Plan: Noctalia community plugins

**Status:** Completed 2026-11-30; all six plugins work on ilmenite, two with a carried patch that is also an open upstream pull request.
**Started:** 2026-11-29
**Owner:** djacu
**Branch:** `djacu/noctalia-community-plugins` (#70); the nix-search patch went to `main` directly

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
  author's own repository stopped at 0.2.6. Upstream:
  noctalia-dev/community-plugins#1655. Tracked in #71.
- nix-search builds its list with a detached `nix-search-tv print` that
  writes `keys.txt.tmp`, and starts no new build while that file exists. The
  first switch made the running Noctalia load the plugin and start a build,
  and the restart of `noctalia.service` that followed killed it, so `/nix`
  returned no results. The package carries `live-refresh-lock.patch`: the
  build records its pid, and a leftover temp file holds a new build back only
  while that process is still running. Rejected: deleting a leftover temp
  file when the service starts (a plugin reload during a live build would
  start a second one), and deleting it from the systemd unit (leaves the
  plugin broken upstream). Upstream: noctalia-dev/community-plugins#1665.
  Tracked in #73.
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
- [x] 5. After a switch on ilmenite, in the live session: each key opens its
  panel, `/nix` returns results, a screencast turns Do Not Disturb on, the
  cheatsheet lists the binds from every included file.
  Result: every key works (owner, 2026-11-29). The cheatsheet shows 132
  bindings, one row per key, and its self-test passes. `/nix` returned no
  results until the patch in task 7. A screen recording started at 21:42:25
  on 2026-11-30 turned Do Not Disturb on in the same second, and it went off
  within 2 seconds of the recording stopping; it was off before the test.
  A Google Meet share of a whole screen at 21:46:34 the same day did the
  same: on in the same second, off within 2 seconds of the share ending.
  Not tried: sharing a single window, and switching what is shared during a
  call.
- [x] 7. nix-search patch. Checked under a mock host with luau: upstream
  starts no build with a leftover temp file, the patched service starts one
  unless the recorded pid is a running build. On ilmenite, with a leftover
  temp file and the pid of a process that did not exist, the refresh command
  rebuilt the list in 2.6 seconds. Not run end to end: a Noctalia restart
  during a build with the patch loaded.
