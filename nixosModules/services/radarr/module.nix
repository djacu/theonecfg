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
    bool
    int
    listOf
    str
    ;

  cfg = config.theonecfg.services.radarr;
  declarative = theonecfg.library.declarative pkgs;
  arrTypes = theonecfg.library.arrTypes;
  pgInstance = config.theonecfg.services.postgres.instances.radarr;
  qbtCfg = config.theonecfg.services.qbittorrent;

  autoDownloadClients = lib.optional (cfg.autoQbittorrent && qbtCfg.enable) (
    declarative.mkQbtDownloadClient {
      port = qbtCfg.webUiPort;
      category = "radarr";
      variant = "movie";
    }
  );
  effectiveDownloadClients = autoDownloadClients ++ cfg.downloadClients;

in
{
  options.theonecfg.services.radarr = {
    enable = mkEnableOption "Radarr (movie manager)";
    domain = mkOption {
      type = str;
      default = "radarr.${config.theonecfg.networking.lanDomain}";
    };
    port = mkOption {
      type = int;
      default = 7878;
    };
    dataDir = mkOption {
      type = str;
      default = "/var/lib/radarr";
    };
    dbPort = mkOption {
      type = int;
      default = 5438;
      description = "Host port that forwards into the Radarr postgres container.";
    };
    rootFolders = mkOption {
      type = listOf arrTypes.rootFolderType;
      default = [ ];
      example = [ { path = "/tank0/media/movies"; } ];
    };
    autoQbittorrent = mkOption {
      type = bool;
      default = true;
      description = ''
        Auto-add a qBittorrent download-client entry pointing at
        ``theonecfg.services.qbittorrent`` (category = "radarr") whenever
        both modules are enabled.
      '';
    };
    downloadClients = mkOption {
      type = listOf arrTypes.downloadClientType;
      default = [ ];
      description = ''
        Manual download client entries. Merged with the auto-derived
        qBittorrent entry (when ``autoQbittorrent = true``).
      '';
    };
    prowlarrTags = mkOption {
      type = listOf str;
      default = [ ];
      description = ''
        Tags carried on this *arr's Prowlarr application entry. See
        sonarr.prowlarrTags for routing semantics.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      services.radarr = {
        enable = true;
        dataDir = cfg.dataDir;
        environmentFiles = [ config.sops.templates."radarr.env".path ];
        settings = {
          server = {
            port = cfg.port;
            bindaddress = "127.0.0.1";
          };
          auth = {
            method = "Forms";
            required = "DisabledForLocalAddresses";
          };
          postgres = {
            host = pgInstance.host;
            port = pgInstance.containerPort;
            user = "radarr";
            mainDb = "radarr-main";
            logDb = "radarr-log";
          };
          log.analyticsEnabled = false;
        };
      };

      users.users.radarr.extraGroups = [ "media" ];

      sops.secrets = {
        "radarr/api-key".owner = "radarr";
        "radarr/postgres-password".owner = "radarr";
      };

      sops.templates."radarr.env" = {
        content = ''
          RADARR__AUTH__APIKEY=${config.sops.placeholder."radarr/api-key"}
          RADARR__POSTGRES__PASSWORD=${config.sops.placeholder."radarr/postgres-password"}
        '';
        owner = "radarr";
      };

      systemd.services.radarr.unitConfig.RequiresMountsFor = map (r: r.path) cfg.rootFolders;

      # Order after the postgres container: the DB host is the container's
      # veth address and pg_hba trusts only that /24. Without this the
      # service can start before the container's route exists, connect via
      # the default route (wrong source IP), and hit a fatal, non-retried
      # pg_hba rejection. Same pattern as the stasharr service.
      systemd.services.radarr.after = [ "container@postgres-radarr.service" ];
      systemd.services.radarr.requires = [ "container@postgres-radarr.service" ];

      # Each rootFolder is sgid 2775 owned by radarr:media so *arr/qbittorrent/jellyfin
      # cross-access works (see media-storage).
      systemd.tmpfiles.rules = map (r: "d ${r.path} 2775 radarr media - -") cfg.rootFolders;

      theonecfg.services.postgres.instances.radarr = {
        version = "16";
        port = cfg.dbPort;
        databases = [
          "radarr-main"
          "radarr-log"
        ];
        owner = "radarr";
      };

      theonecfg.storage.persistence.paths.radarr.directories = mkDefault (
        filter (hasPrefix "/var/lib/") [ cfg.dataDir ]
      );
    }

    (mkIf (cfg.rootFolders != [ ]) (
      declarative.mkArrApiPushService {
        name = "radarr-rootfolders";
        after = [ "radarr.service" ];
        baseUrl = "http://127.0.0.1:${toString cfg.port}";
        apiKeyFile = config.sops.secrets."radarr/api-key".path;
        endpoint = "/api/v3/rootfolder";
        items = cfg.rootFolders;
        comparator = "path";
        noUpdate = true;
      }
    ))

    (mkIf (effectiveDownloadClients != [ ]) (
      declarative.mkArrApiPushService {
        name = "radarr-downloadclients";
        after = [ "radarr.service" ];
        baseUrl = "http://127.0.0.1:${toString cfg.port}";
        apiKeyFile = config.sops.secrets."radarr/api-key".path;
        endpoint = "/api/v3/downloadclient";
        items = effectiveDownloadClients;
      }
    ))

    (mkIf config.theonecfg.services.caddy.enable {
      services.caddy.virtualHosts.${cfg.domain}.extraConfig = ''
        import acme_resolvers
        import forward_auth_kanidm
        reverse_proxy 127.0.0.1:${toString cfg.port}
      '';
    })
  ]);
}
