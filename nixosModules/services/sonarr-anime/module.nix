{
  config,
  lib,
  pkgs,
  theonecfg,
  utils,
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

  cfg = config.theonecfg.services.sonarr-anime;
  declarative = theonecfg.library.declarative pkgs;
  arrTypes = theonecfg.library.arrTypes;
  pgInstance = config.theonecfg.services.postgres.instances.sonarr-anime;
  qbtCfg = config.theonecfg.services.qbittorrent;

  autoDownloadClients = lib.optional (cfg.autoQbittorrent && qbtCfg.enable) (
    declarative.mkQbtDownloadClient {
      port = qbtCfg.webUiPort;
      category = "sonarr-anime";
    }
  );
  effectiveDownloadClients = autoDownloadClients ++ cfg.downloadClients;

  # Mirrors upstream services.sonarr's mkServarrSettingsEnvVars (in
  # nixos/modules/services/misc/servarr/settings-options.nix). Recursively
  # walks settings, producing { <PREFIX>__<SECTION>__<KEY> = "value"; ... }.
  mkSettingsEnvVars =
    prefix: settings:
    lib.pipe settings [
      (lib.mapAttrsRecursive (
        path: value:
        lib.optionalAttrs (value != null) {
          name = lib.toUpper "${prefix}__${lib.concatStringsSep "__" path}";
          value = toString (if lib.isBool value then lib.boolToString value else value);
        }
      ))
      (lib.collect (x: lib.isString (x.name or null) && lib.isString (x.value or null)))
      lib.listToAttrs
    ];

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
      user = "sonarr-anime";
      mainDb = "sonarr-anime-main";
      logDb = "sonarr-anime-log";
    };
    log.analyticsEnabled = false;
  };

in
{
  options.theonecfg.services.sonarr-anime = {
    enable = mkEnableOption "Sonarr (anime instance — second Sonarr alongside the main one)";
    domain = mkOption {
      type = str;
      default = "sonarr-anime.${config.theonecfg.networking.lanDomain}";
    };
    port = mkOption {
      type = int;
      default = 8990;
      description = "Distinct from the main Sonarr's 8989.";
    };
    dataDir = mkOption {
      type = str;
      default = "/var/lib/sonarr-anime";
    };
    dbPort = mkOption {
      type = int;
      default = 5437;
      description = "Host port forwarding into the sonarr-anime postgres container.";
    };
    rootFolders = mkOption {
      type = listOf arrTypes.rootFolderType;
      default = [ ];
      example = [ { path = "/tank0/media/anime"; } ];
    };
    autoQbittorrent = mkOption {
      type = bool;
      default = true;
      description = ''
        Auto-add a qBittorrent download-client entry pointing at
        ``theonecfg.services.qbittorrent`` (category = "sonarr-anime")
        whenever both modules are enabled.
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
      # Our own systemd service (services.sonarr is singleton, so the anime
      # instance is built from scratch using the upstream Sonarr package).
      # Hardening mirrors upstream's services.sonarr.
      systemd.services.sonarr-anime = {
        description = "Sonarr (anime)";
        # Order after the postgres container: the DB host is the container's
        # veth address and pg_hba trusts only that /24. Without this the
        # service can start before the container's route exists, connect via
        # the default route (wrong source IP), and hit a fatal, non-retried
        # pg_hba rejection. Same pattern as the stasharr service.
        after = [
          "network.target"
          "container@postgres-sonarr-anime.service"
        ];
        requires = [ "container@postgres-sonarr-anime.service" ];
        wantedBy = [ "multi-user.target" ];
        environment = mkSettingsEnvVars "SONARR" settings;
        serviceConfig = {
          Type = "simple";
          User = "sonarr-anime";
          Group = "sonarr-anime";
          EnvironmentFile = [ config.sops.templates."sonarr-anime.env".path ];
          ExecStart = utils.escapeSystemdExecArgs [
            (lib.getExe pkgs.sonarr)
            "-nobrowser"
            "-data=${cfg.dataDir}"
          ];
          Restart = "on-failure";

          # Hardening (cloned from upstream services.sonarr)
          CapabilityBoundingSet = "";
          NoNewPrivileges = true;
          ProtectHome = true;
          ProtectClock = true;
          ProtectKernelLogs = true;
          PrivateTmp = true;
          PrivateDevices = true;
          PrivateUsers = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectControlGroups = true;
          RestrictSUIDSGID = true;
          RemoveIPC = true;
          UMask = "0022";
          ProtectHostname = true;
          ProtectProc = "invisible";
          RestrictAddressFamilies = [
            "AF_INET"
            "AF_INET6"
            "AF_UNIX"
          ];
          RestrictNamespaces = true;
          RestrictRealtime = true;
          LockPersonality = true;
          SystemCallArchitectures = "native";
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
            "~@debug"
            "~@mount"
            "@chown"
          ];
        };
        unitConfig.RequiresMountsFor = [ cfg.dataDir ] ++ map (r: r.path) cfg.rootFolders;
      };

      users.users.sonarr-anime = {
        group = "sonarr-anime";
        extraGroups = [ "media" ];
        home = cfg.dataDir;
        isSystemUser = true;
      };
      users.groups.sonarr-anime = { };

      sops.secrets = {
        "sonarr-anime/api-key".owner = "sonarr-anime";
        "sonarr-anime/postgres-password".owner = "sonarr-anime";
      };

      sops.templates."sonarr-anime.env" = {
        content = ''
          SONARR__AUTH__APIKEY=${config.sops.placeholder."sonarr-anime/api-key"}
          SONARR__POSTGRES__PASSWORD=${config.sops.placeholder."sonarr-anime/postgres-password"}
        '';
        owner = "sonarr-anime";
      };

      systemd.tmpfiles.rules = [
        "d ${cfg.dataDir} 0750 sonarr-anime sonarr-anime - -"
      ]
      ++ map (r: "d ${r.path} 2775 sonarr-anime media - -") cfg.rootFolders;

      theonecfg.services.postgres.instances.sonarr-anime = {
        version = "16";
        port = cfg.dbPort;
        databases = [
          "sonarr-anime-main"
          "sonarr-anime-log"
        ];
        owner = "sonarr-anime";
      };

      theonecfg.storage.persistence.paths.sonarr-anime.directories = mkDefault (
        filter (hasPrefix "/var/lib/") [ cfg.dataDir ]
      );
    }

    (mkIf (cfg.rootFolders != [ ]) (
      declarative.mkArrApiPushService {
        name = "sonarr-anime-rootfolders";
        after = [ "sonarr-anime.service" ];
        baseUrl = "http://127.0.0.1:${toString cfg.port}";
        apiKeyFile = config.sops.secrets."sonarr-anime/api-key".path;
        endpoint = "/api/v3/rootfolder";
        items = cfg.rootFolders;
        comparator = "path";
        noUpdate = true;
      }
    ))

    (mkIf (effectiveDownloadClients != [ ]) (
      declarative.mkArrApiPushService {
        name = "sonarr-anime-downloadclients";
        after = [ "sonarr-anime.service" ];
        baseUrl = "http://127.0.0.1:${toString cfg.port}";
        apiKeyFile = config.sops.secrets."sonarr-anime/api-key".path;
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
