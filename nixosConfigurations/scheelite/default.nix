{
  config,
  lib,
  pkgs,
  theonecfg,
  ...
}:
let
  # Path prefixes for tank0-resident state and media. Modules default
  # to /var/lib/<svc> for portability; scheelite overrides to put
  # service state on the bulk pool.
  tankServicesDir = "/tank0/services";
  tankMediaDir = "/tank0/media";
  tankDownloadsDir = "/tank0/downloads";

  declarative = theonecfg.library.declarative pkgs;
in
{
  imports = [
    ./disko.nix
    ./hardware.nix
  ];
  config = {
    system.stateVersion = "24.05";

    # Hardlink identical files in /nix/store inline during writes.
    # Captures the dominant /nix/store duplication at file level, so the
    # local/nix dataset can stay dedup=off (avoids DDT RAM cost).
    nix.settings.auto-optimise-store = true;

    # Base LAN domain. Each service's `domain` defaults to <svc>.<this>;
    # AdGuard's wildcard rewrite covers *.<this>. Real domain registered
    # at Porkbun + Let's Encrypt DNS-01 issuing certs (see Caddy module),
    # so browsers/services trust the certs natively — no per-device CA
    # install needed. Subdomains aren't published in public DNS, so they
    # only resolve via AdGuard on the LAN.
    theonecfg.networking.lanDomain = "scheelite.dev";

    # Use the systemd-boot EFI boot loader.
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.efi.efiSysMountPoint = "/boot";

    # ZFS
    boot.kernelPackages = pkgs.linuxKernel.packages.linux_6_18;
    boot.zfs.forceImportRoot = true;
    boot.zfs.extraPools = [ "scheelite-tank0" ];

    networking.hostId = lib.substring 0 8 (builtins.hashString "sha256" config.networking.hostName);

    time.timeZone = "America/Los_Angeles";

    users.mutableUsers = false;
    users.users.root.initialHashedPassword = "$6$efX.JpKjAey2jrYG$kOt..AuFrPPIVTDncVj7vNkIo4MR/9mYG2SaDV2xpSNDEmk8DRxVNmuMI6hcW.CmD6ZDqdIKCj2MAyHnIdrkl/";

    # Static IP on the VLAN_10_DAN VLAN (pfSense access port untags it,
    # so scheelite sees plain Ethernet on eno1). Chosen outside the
    # VLAN's DHCP pool (10.0.10.10–.100) and clear of existing static
    # reservations (.101, .120). Putting it on the host instead of as
    # a router DHCP reservation keeps scheelite's networking
    # independent of the router (we may swap pfSense for a NixOS-based
    # router later).
    networking.useDHCP = false;
    networking.interfaces.eno1.ipv4.addresses = [
      {
        address = "10.0.10.111";
        prefixLength = 24;
      }
    ];
    networking.defaultGateway = "10.0.10.1";
    # Local AdGuard is the primary resolver so *.<lanDomain>
    # rewrites work for processes on this host. Cloudflare
    # follows as fallback if AdGuard is briefly unavailable
    # (won't resolve LAN domains, but external lookups still work).
    networking.nameservers = [
      "127.0.0.1"
      "1.1.1.1"
      "1.0.0.1"
    ];

    # AdGuard reads /etc/hosts on this host and serves it to any LAN
    # client using scheelite as DNS. NixOS's default loopback alias
    # (`127.0.0.2 scheelite`) would tell every other machine that
    # "scheelite" lives on their own loopback — useless. Drop the alias
    # and map the hostname to its real LAN IP instead so all clients
    # get a reachable address.
    networking.hosts = {
      "127.0.0.2" = lib.mkForce [ ];
      "${(builtins.head config.networking.interfaces.eno1.ipv4.addresses).address}" = [
        config.networking.hostName
      ];
    };

    theonecfg.profiles.common.enable = true;
    theonecfg.profiles.server.enable = true;

    theonecfg.storage.persistence.enable = true;

    theonecfg.storage.zfs-root.enable = true;
    theonecfg.storage.zfs-root.rollback.enable = true;
    theonecfg.storage.zfs-root.rollback.pool = "scheelite-root";

    theonecfg.users.djacu.enable = true;
    users.users.djacu.initialHashedPassword = "$y$j9T$W5JJISgEkrLM1NRu.uGR4/$2GXSsgkFimX46x.h.MqUEiLCuWl9kmV0dJoZtX6e78/";

    # Homelab services (see docs/plans/active/scheelite-homelab-services.md).
    # All disabled until prerequisites are in place. Enable phase-by-phase.
    theonecfg.services = {
      # --- Phase 1: foundation ---
      # Prerequisites: secrets/scheelite.yaml exists with the keys named in each
      # module's sops.secrets.* entries; ZFS datasets created on tank0; router
      # DHCP advertises (scheelite-IP, 1.1.1.1) as DNS.
      sops.enable = true;
      # Routes between the mesh and the LAN for members in the group
      # admin, and forwards nothing else.
      nebula = {
        enable = true;
        gateway.enable = true;
        gateway.lanInterface = "eno1";
      };
      caddy = {
        enable = true;
        acmeEmail = theonecfg.knownUsers.djacu.email;
      };
      adguard = {
        enable = true;
        # Read directly from the static address set on eno1 above.
        # Single source of truth — change the IP in one place.
        lanIp = (builtins.head config.networking.interfaces.eno1.ipv4.addresses).address;
      };
      postgres = {
        enable = true;
        # Per-instance postgres datasets live under /persist so they
        # survive root rollback. The dedicated ZFS datasets at
        # /persist/postgres/<instance> set recordsize=16K (see disko.nix).
        instancesDir = "/persist/postgres";
      };

      # --- Phase 2: identity ---
      # Prerequisites: kanidm/admin and kanidm/idm-admin in scheelite.yaml.
      kanidm = {
        enable = true;
        person = theonecfg.knownUsers.djacu.username;
      };
      oauth2-proxy.enable = true;

      # --- Phase 3: media (declarative via REST one-shots + Recyclarr) ---
      # See docs/plans/active/scheelite-declarative-arr.md for the
      # four-layer approach. Each module reads its API key from sops
      # via env-var injection (Sonarr__Auth__ApiKey etc.).
      jellyfin = {
        enable = true;
        dataDir = "${tankServicesDir}/jellyfin";
        cacheDir = "${tankServicesDir}/jellyfin-cache";
        adminUser = theonecfg.knownUsers.djacu.username;
        plugins = [ pkgs.jellyfin-plugin-stash ];
      };
      qbittorrent = {
        enable = true;
        profileDir = "${tankServicesDir}/qbittorrent";
        downloadsDir = tankDownloadsDir;
        # Save-path for releases that Prowlarr grabs directly from
        # its UI (i.e. not via an *arr). Manual grabs land here
        # before the user sorts/imports them somewhere.
        extraCategories.prowlarr = "${tankDownloadsDir}/prowlarr";
        # Pushed via /api/v2/app/setPreferences on every deploy (see
        # library.declarative mkQbtPushService), so these survive the
        # qBittorrent.conf reinstall the upstream module does on each
        # ExecStartPre. Anything NOT declared here reverts to qBt's
        # defaults (queueing on, 5/3/3 active) on the next restart.
        #
        # queueing_enabled=false: seed every torrent instead of parking
        # most in the queue. Empornium has no minimum seed time (no
        # hit-and-run) and ratio won't build on this niche content (no
        # leechers), so seeding is for availability/bonus rather than
        # obligation — but there's no reason to leave hundreds queued at
        # zero upload. ~616 torrents now; expected to drop as the import
        # backlog and cleanup settle.
        #
        # Space reclaim ("split the difference"): seed each torrent ~14
        # days (Empornium has no minimum, but seed time earns bonus points),
        # then Pause. max_ratio_act=0 is Pause, NOT delete — so unimported
        # torrents are never removed before they're handled. Whisparr's
        # removeCompletedDownloads (set via its API; stored in its DB, so it
        # survives deploys) then removes the *imported* ones once they pause;
        # unimported ones just stay paused on disk. Imports are independent
        # cross-dataset copies, so removing a seeded download never touches
        # the Jellyfin/Stash library.
        preferences = {
          queueing_enabled = false;
          max_seeding_time_enabled = true;
          max_seeding_time = 20160; # 14 days, in minutes — tune freely
          max_ratio_act = 0; # 0 = Pause when a limit is hit (never deletes)
          # Never download the ad clips some JAV release groups bundle with
          # every movie; otherwise each one becomes an entry in namer's
          # failed/ list. qBt marks a file "do not download" at add time
          # when its name or any parent folder's name matches a pattern
          # (wildcards, case-insensitive, whole name). The setting is
          # global: on 2026-12-05 these matched files only in the whisparr
          # category, none larger than 127 MB. Renamed promo clips
          # (<CODE>-EP.mp4 and the like) are left out on purpose, since a
          # suffix pattern could match real files. The same packs carry
          # Android installers and internet shortcuts to ad sites: on
          # 2026-12-06 *.apk and *.url matched 1819 files, all in the
          # whisparr category, none larger than 9 MB.
          excluded_file_names_enabled = true;
          excluded_file_names = lib.concatStringsSep "\n" [
            "2048"
            "宣傳文件"
            "*22HY.CC*"
            "*GM85.CC*"
            "*369HG.CC*"
            "*996gg.cc*"
            "台湾uu美少女直播*"
            "社 區 最 新 情 報.*"
            "★還在看A片*"
            "*鬥羅3D*"
            "*糖果短剧*"
            "*PLUS18GAMES*"
            "*AI短剧*"
            "*AI短劇*"
            "manko.fun.*"
            "91Fans.*"
            "樂搜十大排行.*"
            "約会.*"
            "遊戲大戰.*"
            "*.apk"
            "*.url"
          ];
        };
      };
      # prowlarrTags follow a content-type taxonomy: each app's tag list
      # describes what it consumes; each indexer's tag list (below) describes
      # what it serves. Prowlarr's intersect rule routes accordingly.
      # Taxonomy: tv | movies | anime | adult | music | books.
      sonarr = {
        enable = true;
        dataDir = "${tankServicesDir}/sonarr";
        rootFolders = [ { path = "${tankMediaDir}/tv"; } ];
        prowlarrTags = [ "tv" ];
      };
      sonarr-anime = {
        enable = true;
        dataDir = "${tankServicesDir}/sonarr-anime";
        rootFolders = [ { path = "${tankMediaDir}/anime"; } ];
        prowlarrTags = [ "anime" ];
      };
      stash = {
        enable = true;
        dataDir = "${tankServicesDir}/stash";
        apiKeyFile = config.sops.secrets."stash/api-key".path;
        stashes = [
          { path = "${tankMediaDir}/adult"; }
        ];
        stashBoxes = [
          {
            name = "StashDB";
            endpoint = "https://stashdb.org/graphql";
            apiKeyFile = config.sops.secrets."stashdb/api-key".path;
          }
        ];
        scheduledMaintenance = {
          enable = true;
          # The defaults of Stash 0.32's Identify dialog, plus a tag on
          # each kind of skipped scene.
          identify = {
            sources = [
              { source.stash_box_endpoint = "https://stashdb.org/graphql"; }
              { source.scraper_id = "builtin_autotag"; }
            ];
            options = {
              fieldOptions = [
                {
                  field = "title";
                  strategy = "OVERWRITE";
                }
                {
                  field = "studio";
                  strategy = "MERGE";
                  createMissing = true;
                }
                {
                  field = "performers";
                  strategy = "MERGE";
                  createMissing = true;
                }
                {
                  field = "tags";
                  strategy = "MERGE";
                  createMissing = true;
                }
              ];
              skipMultipleMatches = true;
              skipMultipleMatchTag = "Identify: Multiple Matches";
              skipSingleNamePerformers = true;
              skipSingleNamePerformerTag = "Identify: Single Name Performer";
            };
          };
        };
      };
      radarr = {
        enable = true;
        dataDir = "${tankServicesDir}/radarr";
        rootFolders = [ { path = "${tankMediaDir}/movies"; } ];
        prowlarrTags = [ "movies" ];
      };
      whisparr = {
        enable = true;
        dataDir = "${tankServicesDir}/whisparr";
        rootFolders = [ { path = "${tankMediaDir}/adult"; } ];
        prowlarrTags = [ "adult" ];
        # 206 of the 416 studio folders hold a single scene, which
        # Jellyfin names after the folder instead of the file. Stash,
        # the only provider left on that library, titles ~18% of the
        # scenes with the bare product code ("MINT-006") where the
        # filename carries the full title. The sidecars make Whisparr's
        # filename the authority for both.
        nfoSidecars.enable = true;
        # javEpisodeFormat ships as "{External Id}", which renders the bare
        # TPDb slug ("scop-931.mp4") for any site typed `jav` — one of 472
        # here. Blank makes FileNameBuilder fall back to the standard
        # format. Not "{External Id} {Episode CleanTitle}": TPDb JAV titles
        # already start with the code, so that duplicates it and the
        # redundant prefix eats into maxEpisodeTitleLength.
        naming = {
          renameEpisodes = true;
          standardEpisodeFormat = "{Release-Date} - {Site Title} - {Episode CleanTitle} [{Quality Full}]";
          javEpisodeFormat = "";
          seriesFolderFormat = "{Site Title}";
        };
      };
      namer = {
        enable = true;
        dataDir = "${tankServicesDir}/namer";
      };
      prowlarr = {
        enable = true;
        dataDir = "${tankServicesDir}/prowlarr";
        # Public Cardigann indexers — no auth, work without FlareSolverr
        # (verified May 2026; 1337x and TorrentGalaxy are CF-blocked and
        # excluded). Tagged anime/adult routes to sonarr-anime / whisparr
        # respectively (prowlarrTags above match these labels).
        # Empornium is a private adult tracker the user has an account
        # on; deferred to a follow-up commit once empornium/* are added
        # to secrets/scheelite.yaml.
        # Each indexer is tagged with every content type it advertises.
        # See `theonecfg.services.<arr>.prowlarrTags` above for app-side
        # consumption tags and the routing taxonomy.
        indexers = [
          # EZTV dropped — eztvx.to is Cloudflare-protected in 2026; can
          # revisit once FlareSolverr or a configurable mirror works.
          (declarative.mkCardigannIndexer {
            name = "YTS";
            definitionFile = "yts";
            tags = [ "movies" ];
          })
          (declarative.mkCardigannIndexer {
            name = "LimeTorrents";
            definitionFile = "limetorrents";
            # LimeTorrents advertises TV+Movies+Music+Books+anime
            # subcategory per its schema. Tagged with everything; future
            # Lidarr/Readarr will pick it up automatically.
            tags = [
              "tv"
              "movies"
              "anime"
              "music"
              "books"
            ];
          })
          # kickasstorrents.ws dropped — Cloudflare-blocked in 2026
          # ("Unable to access kickass.ws, blocked by CloudFlare
          # Protection." per Prowlarr POST 400). Same revisit conditions
          # as EZTV.
          (declarative.mkCardigannIndexer {
            name = "Nyaa.si";
            definitionFile = "nyaasi";
            tags = [ "anime" ];
          })
          (declarative.mkCardigannIndexer {
            name = "sukebei.nyaa.si";
            definitionFile = "sukebeinyaasi";
            tags = [ "adult" ];
          })
          # Empornium — private adult tracker. Username/password injected
          # at runtime from sops via the `_usernameFile`/`_passwordFile`
          # markers that mkArrApiPushService's secret-injection step
          # resolves. The 2FA variant is `empornium2fa` if needed later.
          (declarative.mkCardigannIndexerWithCreds {
            name = "Empornium";
            definitionFile = "empornium";
            usernameFile = config.sops.secrets."empornium/username".path;
            passwordFile = config.sops.secrets."empornium/password".path;
            tags = [ "adult" ];
          })
        ];
        # Prowlarr's own download client — only used when grabbing
        # releases directly from Prowlarr's UI (the *arrs each have
        # their own qBittorrent client, pushed via the *arr's own
        # download-clients reconciler). Without this, Prowlarr UI
        # grabs fail with `DownloadClientUnavailableException:
        # Torrent Download client isn't configured yet`. The
        # `prowlarr` category routes to ${tankDownloadsDir}/prowlarr
        # via qbittorrent.extraCategories above.
        downloadClients = [
          (declarative.mkQbtDownloadClient {
            port = config.theonecfg.services.qbittorrent.webUiPort;
            category = "prowlarr";
            variant = "prowlarr";
          })
        ];
      };
      pinchflat = {
        enable = false;
        mediaDir = "${tankMediaDir}/youtube";
      };
      recyclarr.enable = true;
      jellyseerr.enable = true;
      stasharr = {
        enable = true;
        dataDir = "${tankServicesDir}/stasharr";
        bootstrapAdmin = {
          usernameFile = config.sops.secrets."stasharr/admin-username".path;
          passwordFile = config.sops.secrets."stasharr/admin-password".path;
        };
        # Stasharr's server-side fetch goes loopback (it has no
        # kanidm session for *.scheelite.dev — those vhosts gate
        # behind forward_auth_kanidm).
        integrations = [
          {
            type = "WHISPARR";
            baseUrl = "http://127.0.0.1:${toString config.theonecfg.services.whisparr.port}";
            apiKeyFile = config.sops.secrets."whisparr/api-key".path;
          }
          {
            type = "STASH";
            baseUrl = "http://127.0.0.1:${toString config.theonecfg.services.stash.port}";
            apiKeyFile = config.sops.secrets."stash/api-key".path;
          }
          {
            type = "STASHDB";
            baseUrl = "https://stashdb.org/graphql";
            apiKeyFile = config.sops.secrets."stashdb/api-key".path;
          }
        ];
      };

      # --- Phase 4: apps with DBs ---
      # Each enables its own postgres instance (defined in the service module).
      # Prerequisites: <app>/admin-password and <app>/db-password (where used)
      # plus kanidm/oauth-<app> for OIDC.
      nextcloud = {
        enable = false;
        dataDir = "${tankServicesDir}/nextcloud";
      };
      immich = {
        enable = false;
        mediaLocation = "${tankMediaDir}/photos";
      };
      paperless = {
        enable = true;
        dataDir = "${tankServicesDir}/paperless";
        mediaDir = "${tankServicesDir}/paperless/media";
        consumptionDir = "${tankServicesDir}/paperless/consume";
      };

      # --- Phase 5: monitoring ---
      monitoring.prometheus.enable = true;
      monitoring.node-exporter.enable = true;
      monitoring.zfs-exporter.enable = true;
      # SAS drive temperatures via smartctl_exporter — Scrutiny's
      # collector (0.8.6/0.9.2) parses SAS temps as null and the UI
      # shows them as ∞; this exporter feeds the same data into
      # Prometheus where Grafana can graph it correctly.
      monitoring.smartctl-exporter.enable = true;
      monitoring.loki = {
        enable = true;
        dataDir = "${tankServicesDir}/loki";
      };
      monitoring.alloy.enable = true;
      monitoring.grafana.enable = true;
      monitoring.scrutiny.enable = true;

      # --- Phase 6: dashboard (per scheelite-homepage-dashboard.md) ---
      # Glances supplies system-stats to the Homepage `glances`
      # widget on loopback and serves its own UI on glances.<lan>.
      # Homepage auto-derives every tile from the enabled services
      # above.
      glances.enable = true;
      homepage.enable = true;
    };

    # Indexer-specific credentials (sops). These live in the host
    # config rather than the prowlarr module because they're tied to
    # specific indexer entries declared above (Empornium); we'd
    # populate per-host on a per-tracker basis.
    sops.secrets."empornium/username".owner = "prowlarr";
    sops.secrets."empornium/password".owner = "prowlarr";
    sops.secrets."stashdb/api-key".owner = "stash";
    sops.secrets."stash/api-key".owner = "stash";
    sops.secrets."stasharr/admin-username".owner = "stasharr";
    sops.secrets."stasharr/admin-password".owner = "stasharr";

    # Downloads must be group-writable (0664): fs.protected_hardlinks
    # requires rw for a non-owner (the namer user) to hardlink them for
    # the import-rescue pipeline. Existing files get a one-time
    # `chmod -R g+w /tank0/downloads/whisparr` at deploy time (see
    # docs/plans/active/whisparr-namer-import-rescue.md).
    systemd.services.qbittorrent.serviceConfig.UMask = "0002";
  };
}
