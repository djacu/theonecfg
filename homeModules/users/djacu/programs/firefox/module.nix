{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.theonecfg.users.djacu;
  cfgFirefox = cfg.programs.firefox;

  addons = pkgs.nur.repos.rycee.firefox-addons;

  # The add-ons with a button on the toolbar, in this order. The buttons of
  # the others are in the extensions menu.
  toolbarAddons = [
    addons.ublock-origin
    addons.bitwarden
    addons.darkreader
  ];

  # Firefox names an add-on's button after the add-on's id, in lower case and
  # with "_" for every character other than a-z, 0-9, "_" and "-".
  buttonId =
    addon:
    lib.stringAsChars (c: if builtins.match "[a-z0-9_-]" c == null then "_" else c) (
      lib.toLower addon.addonId
    )
    + "-browser-action";

  # Where Home Manager links the add-ons of the profile.
  addonsDir = "${config.home.homeDirectory}/${config.programs.firefox.profilesPath}/${config.programs.firefox.profiles.personal.path}/extensions";

  toolbarButtons = map buttonId toolbarAddons;
  allButtons = map buttonId config.programs.firefox.profiles.personal.extensions.packages;

  # Firefox's saved toolbar layout, as it writes it itself. It is set whole,
  # so Firefox starts with this layout every time and a button moved by hand
  # is back in its place after a restart. The layout is the one Firefox 161
  # has with vertical tabs, without the buttons "New Tab" (new-tab-button)
  # and "Search and manage tabs" (alltabs-button) and without the two of
  # Smart Window (smartwindow-group-tabs-button, ai-window-toggle), which
  # Firefox only creates when that feature is on. A button that a later
  # Firefox adds shows up at each start until it is listed here.
  toolbarLayout = {
    placements = {
      widget-overflow-fixed-list = [ ];
      unified-extensions-area = lib.subtractLists toolbarButtons allButtons;
      nav-bar = [
        "sidebar-button"
        "back-button"
        "forward-button"
        "stop-reload-button"
        "customizableui-special-spring1"
        "vertical-spacer"
        "urlbar-container"
        "customizableui-special-spring2"
        "downloads-button"
        "fxa-toolbar-menu-button"
        "reset-pbm-toolbar-button"
      ]
      ++ toolbarButtons
      ++ [ "unified-extensions-button" ];
      toolbar-menubar = [ "menubar-items" ];
      TabsToolbar = [ ];
      vertical-tabs = [ "tabbrowser-tabs" ];
      PersonalToolbar = [ "personal-bookmarks" ];
    };
    # Buttons Firefox has placed once and does not place again.
    seen = [
      "reset-pbm-toolbar-button"
      "ai-window-toggle"
      "developer-button"
      "screenshot-button"
      "smartwindow-group-tabs-button"
    ]
    ++ allButtons;
    dirtyAreaCache = [
      "unified-extensions-area"
      "nav-bar"
      "TabsToolbar"
      "vertical-tabs"
      "PersonalToolbar"
      "toolbar-menubar"
    ];
    currentVersion = 28;
    newElementCount = 3;
  };
in
{
  options.theonecfg.users.djacu.programs.firefox = {
    enable = lib.mkEnableOption "djacu firefox config";
    tridactyl.enable = lib.mkEnableOption "djacu firefox tridactyl config" // {
      default = cfgFirefox.enable;
    };
  };

  config = lib.mkIf (cfg.enable && cfgFirefox.enable) (
    lib.mkMerge [
      {
        programs.firefox = {

          enable = true;

          package = pkgs.firefox.override {
            nativeMessagingHosts = (lib.optional cfgFirefox.tridactyl.enable pkgs.tridactyl-native);
          };

          policies = {
            # Removes the "Import bookmarks" button from the bookmarks toolbar
            # and keeps a new profile from getting it. The import wizard is
            # turned off with it.
            DisableProfileImport = true;

            # Firefox does not ask to be the default browser, at startup or in
            # its messages. It is made the default below.
            DontCheckDefaultBrowser = true;

            # Add-on versions come from the pinned NUR alone. With Firefox's
            # own updater on, an add-on moved to its newest release and went
            # back to the pinned one at the next switch.
            ExtensionUpdate = false;

            # No "Mozilla Firefox" folder of four bookmarks in a new profile.
            # A profile that already ran keeps the ones it has.
            NoDefaultBookmarks = true;

            # Only the add-ons of the profile below may be installed. At
            # startup Firefox removes every other add-on from the profile,
            # also a copy it downloaded itself of one that is no longer
            # listed, and it refuses an add-on installed by hand.
            ExtensionSettings = {
              "*".installation_mode = "blocked";
            }
            // lib.listToAttrs (
              map (
                addon: lib.nameValuePair addon.addonId { installation_mode = "allowed"; }
              ) config.programs.firefox.profiles.personal.extensions.packages
            );
          };

          profiles.personal = {
            id = 0;
            name = "Personal";
            isDefault = true;
            extensions.packages =
              with pkgs.nur.repos.rycee.firefox-addons;
              (
                [
                  bitwarden
                  # bypass-paywalls-clean # TODO: find a replacement
                  clearurls
                  consent-o-matic
                  darkreader
                  simple-translate
                  sponsorblock
                  ublock-origin
                ]
                ++ (lib.optional cfgFirefox.tridactyl.enable tridactyl)
              );

            settings = {
              "browser.bookmarks.showMobileBookmarks" = true; # Mobile bookmarks
              "browser.contextual-password-manager.enabled" = false; # No passwords tool in the sidebar
              "browser.download.useDownloadDir" = false; # Ask for download location
              "browser.newtabpage.activity-stream.feeds.section.topstories" = false; # Disable top stories
              "browser.newtabpage.activity-stream.feeds.system.topstories" = false; # Disable top stories
              "browser.newtabpage.activity-stream.showSponsored" = false; # Disable sponsored stories
              "browser.newtabpage.activity-stream.showSponsoredTopSites" = false; # Disable sponsored shortcuts
              "browser.newtabpage.activity-stream.showWeather" = false; # Disable the weather widget
              "browser.toolbars.bookmarks.visibility" = "never"; # Hide the bookmarks toolbar
              "browser.uiCustomization.state" = builtins.toJSON toolbarLayout; # Toolbar layout
              "extensions.autoDisableScopes" = 0; # Auto enable extensions
              "extensions.formautofill.addresses.enabled" = false; # Disable built-in address saving
              "extensions.formautofill.creditCards.enabled" = false; # Disable built-in card saving
              "media.eme.enabled" = true; # Enable DRM
              "privacy.globalprivacycontrol.enabled" = true; # Send Global Privacy Control
              "sidebar.main.tools" = "tridactyl.vim@cmcaine.co.uk,{446900e4-71c2-419f-a6a7-df9c091e268b}"; # Sidebar launcher: Tridactyl and Bitwarden only
              "sidebar.verticalTabs" = true; # Vertical tabs
              "signon.autofillForms" = false; # Disable built-in form-filling
              "signon.rememberSignons" = false; # Disable built-in password manager
              "ui.systemUsesDarkTheme" = true; # Dark mode
            };

            search.engines = {
              "Nix Packages" = {
                urls = [
                  {
                    template = "https://search.nixos.org/packages";
                    params = [
                      {
                        name = "type";
                        value = "packages";
                      }
                      {
                        name = "channel";
                        value = "unstable";
                      }
                      {
                        name = "query";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@np" ];
              };

              "NixOS Options" = {
                urls = [
                  {
                    template = "https://search.nixos.org/options";
                    params = [
                      {
                        name = "type";
                        value = "packages";
                      }
                      {
                        name = "channel";
                        value = "unstable";
                      }
                      {
                        name = "query";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
                definedAliases = [ "@no" ];
              };

              "nix.dev" = {
                urls = [
                  {
                    template = "https://nix.dev/search.html";
                    params = [
                      {
                        name = "q";
                        value = "{searchTerms}";
                      }
                    ];
                  }
                ];
                icon = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake-white.svg";
                definedAliases = [ "@nd" ];
              };

              "bing".metaData.hidden = true;
              "ebay".metaData.hidden = true;
              "google".metaData.alias = "@g";
            };
            search.force = true;
          };
        };
      }

      # Firefox reads an add-on in the profile again only when the path or
      # the time stamp of its file changes. Home Manager links each add-on
      # into the Nix store, where every file has the same time stamp, so a
      # newer version behind the same link went unnoticed. A copy gets a new
      # time stamp. Home Manager leaves a copy alone while it is identical
      # to the pinned file, and puts its link back when it is not.
      {
        home.activation.firefoxAddonCopies = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          for addon in ${lib.escapeShellArg addonsDir}/*.xpi; do
            if [ -L "$addon" ]; then
              run ${pkgs.coreutils}/bin/cp --remove-destination "$(${pkgs.coreutils}/bin/readlink -f "$addon")" "$addon"
            fi
          done
        '';
      }

      # Open links and HTML files in Firefox. xdg-mime edits
      # ~/.config/mimeapps.list in place, so the entries apps add themselves
      # are kept; xdg.mimeApps would take over the whole file instead.
      (lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        home.activation.firefoxDefaultBrowser = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
          run ${pkgs.xdg-utils}/bin/xdg-mime default firefox.desktop x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml
        '';
      })

      (lib.mkIf cfgFirefox.tridactyl.enable {
        home.file.".config/tridactyl/tridactylrc".text = ''
          " "
          " " Unbind
          " "
          "
          " " Use browser's native find with Ctrl-f
          unbind <C-f>
          "
          " " Use browser's bookmarks sidebar with Ctrl-b
          unbind <C-b>
          "
          " "
          " " Binds
          " "
          "
          " " Disable tridactyl on this page
          command shutup mode ignore
          "
          " " Search forward/backword
          bind / fillcmdline find
          bind ? fillcmdline find -?
          "
          " " Go to next/previous match
          bind n findnext 1
          bind N findnext -1
          "
          " " GitHub pull request checkout command to clipboard (only works if you're a collaborator or above)
          bind yp composite js document.getElementById("clone-help-step-1").textContent.replace("git checkout -b", "git checkout -B").replace("git pull ", "git fetch ") + "git reset --hard " + document.getElementById("clone-help-step-1").textContent.split(" ")[3].replace("-","/") | yank
          " 
          " " Git{Hub,Lab} git clone via SSH yank
          bind yg composite js "git clone " + document.location.href.replace(/https?:\/\//,"git@").replace("/",":").replace(/$/,".git") | clipboard yank
          "
          " " Binds for new reader mode
          bind gr reader
          bind gR reader --tab
          "
          " "
          " " Commands
          " "
          "
          " " Bookmark every tab of the window in a new folder under Other Bookmarks:
          " " bmarkall <folder name>. Without a name it asks for one.
          command bmarkall jsb -d€ (name => name ? browser.tabs.query({currentWindow: true, hidden: false}).then(tabs => browser.bookmarks.create({title: name}).then(folder => tabs.reduce((done, t) => done.then(n => browser.bookmarks.create({parentId: folder.id, title: t.title, url: t.url}).then(() => n + 1, () => n)), Promise.resolve(0)).then(n => tri.excmds.fillcmdline_tmp(3000, "Bookmarked " + n + " of " + tabs.length + " tabs in Other Bookmarks/" + name)))) : tri.excmds.fillcmdline("bmarkall"))(JS_ARGS.slice(1).join(" ").trim())€
          "
          " " Open Firefox's bookmark manager, the Library window. Through the native
          " " messenger, since an add-on cannot open Firefox's own pages.
          command bmarkmgr exclaim_quiet ${config.programs.firefox.finalPackage}/bin/firefox -chrome chrome://browser/content/places/places.xhtml
          "
          " "
          " " Misc
          " "
          "
          colorscheme dark
          "
          " " Defaults to 300ms but I'm a 'move fast and close the wrong tabs' kinda chap
          set hintdelay 100
          " 
          " "
          " " Quickmarks - use go[key], gn[key], or gw[key] to open, tabopen, or winopen the URL respectively
          " "
          "
          quickmark c calendar.google.com
          quickmark g github.com
          quickmark y youtube.com
          " 
          " "
          " " Search URLs - use (o|t|w) <url> <search-terms>
          " "
          "
          " " Delete default github searchurl
          setnull searchurls.github
          "
          " " Set search urls
          set searchurls.gh https://github.com/search?q=
          set searchurls.yt https://www.youtube.com/results?search_query=
          set searchurls.hm https://home-manager-options.extranix.com/?query=
          set searchurls.np https://search.nixos.org/packages?channel=unstable&from=0&size=50&sort=relevance&type=packages&query=
          set searchurls.no https://search.nixos.org/options?channel=unstable&from=0&size=50&sort=relevance&type=packages&query=
          set searchurls.nd https://nix.dev/search.html?q=
          "
        '';
      })
    ]
  );
}
