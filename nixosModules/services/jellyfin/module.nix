{
  config,
  lib,
  pkgs,
  theonecfg,
  ...
}:
let

  inherit (lib.lists)
    filter
    ;

  inherit (lib.modules)
    mkDefault
    mkIf
    mkMerge
    ;

  inherit (lib.options)
    mkEnableOption
    mkOption
    ;

  inherit (lib.strings)
    hasPrefix
    ;

  inherit (lib.types)
    attrsOf
    bool
    int
    listOf
    package
    str
    ;

  cfg = config.theonecfg.services.jellyfin;
  declarative = theonecfg.library.declarative pkgs;
  arrTypes = theonecfg.library.arrTypes;

  baseUrl = "http://127.0.0.1:${toString cfg.port}";

  sonarrCfg = config.theonecfg.services.sonarr;
  sonarrAnimeCfg = config.theonecfg.services.sonarr-anime;
  radarrCfg = config.theonecfg.services.radarr;
  whisparrCfg = config.theonecfg.services.whisparr;
  pinchflatCfg = config.theonecfg.services.pinchflat;

  # Auto-derived libraries from enabled *arr / pinchflat modules. Library
  # paths follow whatever each *arr's rootFolders is configured to point at,
  # so the host's path policy (e.g. /tank0/media/...) doesn't need to be
  # repeated here.
  autoLibraries =
    lib.optionalAttrs sonarrCfg.enable {
      "TV Shows" = {
        paths = map (r: r.path) sonarrCfg.rootFolders;
        type = "tvshows";
      };
    }
    // lib.optionalAttrs sonarrAnimeCfg.enable {
      "Anime" = {
        paths = map (r: r.path) sonarrAnimeCfg.rootFolders;
        type = "tvshows";
      };
    }
    // lib.optionalAttrs radarrCfg.enable {
      "Movies" = {
        paths = map (r: r.path) radarrCfg.rootFolders;
        type = "movies";
      };
    }
    // lib.optionalAttrs whisparrCfg.enable {
      "Adult" = {
        paths = map (r: r.path) whisparrCfg.rootFolders;
        type = "movies";
        # A studio folder holding a single scene resolves to an item named
        # after the folder (see whisparr.nfoSidecars), and TheMovieDb then
        # answers that: "Scoop" came back as the 2024 film, poster and all.
        # Stash is the only provider that identifies by file path rather
        # than by title, so it is the only one this library may ask.
        #
        # Leaving MetadataFetchers unset is NOT equivalent to listing every
        # provider: BaseItemManager.IsMetadataFetcherEnabled treats a null
        # TypeOptions as "everything enabled". It has to be an explicit list.
        # The NFO reader is a *local* provider and is unaffected by it.
        options.LibraryOptions.TypeOptions = [
          {
            Type = "Movie";
            MetadataFetchers = [ "Stash" ];
            MetadataFetcherOrder = [ "Stash" ];
            ImageFetchers = [
              "Stash"
              "Embedded Image Extractor"
              "Screen Grabber"
            ];
            ImageFetcherOrder = [
              "Stash"
              "Embedded Image Extractor"
              "Screen Grabber"
            ];
          }
        ];
      };
    }
    // lib.optionalAttrs pinchflatCfg.enable {
      "YouTube" = {
        paths = [ pinchflatCfg.mediaDir ];
        type = "homevideos";
      };
    };

  effectiveLibraries =
    if cfg.autoLibraries then autoLibraries // cfg.extraLibraries else cfg.extraLibraries;

in
{
  options.theonecfg.services.jellyfin = {
    enable = mkEnableOption "Jellyfin media server";
    domain = mkOption {
      type = str;
      default = "jellyfin.${config.theonecfg.networking.lanDomain}";
    };
    port = mkOption {
      type = int;
      default = 8096;
    };
    dataDir = mkOption {
      type = str;
      default = "/var/lib/jellyfin";
    };
    cacheDir = mkOption {
      type = str;
      default = "/var/cache/jellyfin";
    };
    serverName = mkOption {
      type = str;
      default = config.networking.hostName;
      defaultText = lib.literalExpression "config.networking.hostName";
      description = "Friendly name shown to Jellyfin clients.";
    };
    adminUser = mkOption {
      type = str;
      description = ''
        Admin username created during the wizard bootstrap. Must be a
        key in theonecfg.knownUsers (jellyseerr looks up its email
        from there).
      '';
    };
    autoLibraries = mkOption {
      type = bool;
      default = true;
      description = ''
        Auto-derive libraries from enabled *arr / pinchflat modules.
        Each *arr contributes its configured rootFolders; pinchflat
        contributes its mediaDir. Disabled modules are skipped.
      '';
    };
    extraLibraries = mkOption {
      type = attrsOf arrTypes.jellyfinLibraryType;
      default = { };
      description = "Additional libraries beyond the auto-derived ones.";
    };
    plugins = mkOption {
      type = listOf package;
      default = [ ];
      description = ''
        Jellyfin plugin packages to install. Each package must place its
        dll(s) at `$out/share/<pname>/`. The module copies each into
        `${cfg.dataDir}/plugins/<pname>_<version>/` via a oneshot
        service that runs before jellyfin.service.

        Plugin configuration (per-plugin settings, secrets) is set in the
        Jellyfin UI after install; that state persists in the same config
        directory.

        That state is NOT managed here, which matters when a secret it
        holds is rotated. The Stash plugin keeps its own copy of Stash's
        API key in `plugins/configurations/Jellyfin.Plugin.Stash.xml`, so
        rotating `stash/api-key` in sops updates Stash's own config.yml
        and silently leaves the plugin authenticating with the old key.
        The symptom is the Adult library losing performers, tags and
        artwork with nothing logged. Re-point the plugin by hand in the
        Jellyfin UI as part of any such rotation.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      services.jellyfin = {
        enable = true;
        dataDir = cfg.dataDir;
        cacheDir = cfg.cacheDir;
      };

      # Read access to /tank0/media/* (each rootFolder is sgid 2775 with
      # group=media). 0755 "other" would also let jellyfin read, but media
      # group membership keeps the option open for "save metadata into
      # media folders" features which need write.
      users.users.jellyfin.extraGroups = [ "media" ];

      # Upstream creates dataDir/configDir/logDir/cacheDir via tmpfiles and
      # sets RequiresMountsFor on configDir/logDir/cacheDir (but not dataDir).
      # We add dataDir + each library's path.
      systemd.services.jellyfin.unitConfig.RequiresMountsFor = [
        cfg.dataDir
      ]
      ++ lib.concatMap (library: library.paths) (lib.attrValues effectiveLibraries);

      # Jellyfin's PluginManager.CreatePluginInstance writes back to meta.json
      # on every successful load (to normalize version/status fields). Symlinks
      # into /nix/store are read-only; the write fails and the plugin is
      # disabled. Copy plugin files into a writable directory instead. Negligible
      # disk cost (~hundreds of KB per plugin); plugin updates pick up on every
      # nixos-rebuild because the script body changes when the store paths do.
      # Earlier versions of the same plugin are removed first: Jellyfin keys
      # plugins by GUID and two copies with the same assembly version leave it
      # to chance which one loads.
      systemd.services.jellyfin-plugins-install = mkIf (cfg.plugins != [ ]) {
        description = "Install Jellyfin plugins into ${cfg.dataDir}/plugins";
        before = [ "jellyfin.service" ];
        requiredBy = [ "jellyfin.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          set -euo pipefail
          pluginsDir=${cfg.dataDir}/plugins
          install -d -m 0700 -o ${config.services.jellyfin.user} -g ${config.services.jellyfin.group} "$pluginsDir"
          ${lib.concatMapStringsSep "\n" (plugin: ''
            dest="$pluginsDir/${plugin.pname}_${plugin.version}"
            rm -rf "$pluginsDir/${plugin.pname}_"*
            cp -r ${plugin}/share/${plugin.pname} "$dest"
            chmod -R u+w "$dest"
            chown -R ${config.services.jellyfin.user}:${config.services.jellyfin.group} "$dest"
          '') cfg.plugins}
        '';
      };

      sops.secrets."jellyfin/admin-password".owner = "jellyfin";

      theonecfg.storage.persistence.paths.jellyfin.directories = mkDefault (
        filter (hasPrefix "/var/lib/") [ cfg.dataDir ]
      );
    }

    # Run-once admin user bootstrap via /Startup/* endpoints. Idempotent.
    (declarative.mkJellyfinBootstrap {
      inherit baseUrl;
      serverName = cfg.serverName;
      adminUser = cfg.adminUser;
      adminPasswordFile = config.sops.secrets."jellyfin/admin-password".path;
    })

    # Library reconciliation via /Library/VirtualFolders.
    (mkIf (effectiveLibraries != { }) (
      declarative.mkJellyfinLibrarySync {
        inherit baseUrl;
        adminUser = cfg.adminUser;
        adminPasswordFile = config.sops.secrets."jellyfin/admin-password".path;
        libraries = effectiveLibraries;
      }
    ))

    (mkIf config.theonecfg.services.caddy.enable {
      services.caddy.virtualHosts.${cfg.domain}.extraConfig = ''
        import acme_resolvers
        reverse_proxy 127.0.0.1:${toString cfg.port}
      '';
    })
  ]);
}
