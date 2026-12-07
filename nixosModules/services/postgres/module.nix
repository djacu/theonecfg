{
  config,
  lib,
  pkgs,
  ...
}:
let

  inherit (lib.lists)
    filter
    ;

  inherit (lib.modules)
    mkDefault
    mkIf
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
    listOf
    int
    str
    submodule
    ;

  inherit (lib.attrsets)
    mapAttrs'
    nameValuePair
    ;

  cfg = config.theonecfg.services.postgres;

  # Each instance gets its own /24 on the veth, indexed by (port - 5432).
  # E.g. instance.port=5436 → idx 4 → 10.233.4.{1,2}.
  subnetIndex = port: port - 5432;
  containerHost = port: "10.233.${toString (subnetIndex port)}.2";
  containerGateway = port: "10.233.${toString (subnetIndex port)}.1";

  instanceModule =
    { config, name, ... }:
    {
      options = {
        version = mkOption {
          type = str;
          default = "16";
          description = "Major postgres version (e.g. \"16\"). Must match a pkgs.postgresql_<n> attribute.";
        };
        port = mkOption {
          type = int;
          description = "Host port forwarded to the container's postgres (5432 inside).";
        };
        databases = mkOption {
          type = listOf str;
          default = [ name ];
          description = "Databases to ensure exist.";
        };
        owner = mkOption {
          type = str;
          default = name;
          description = "Postgres role granted ownership of databases.";
        };
        extensions = mkOption {
          type = listOf str;
          default = [ ];
          description = ''
            Extension package attribute names. Each is looked up as
            `pkgs.postgresql_<version>.pkgs.<name>` and added to the container's
            postgres.extraPlugins.
          '';
        };
        # Address other host services should use to reach this instance.
        # The forwardPorts directive (host:${port} → container:5432) only
        # installs PREROUTING DNAT rules, so host-local connections to
        # 127.0.0.1:${port} are not redirected and get connection-refused.
        # Reach the container via the veth address instead — pg_hba.conf
        # below trusts this /24 anyway.
        host = mkOption {
          type = str;
          readOnly = true;
          default = containerHost config.port;
          description = "Container's veth address; use from the host instead of 127.0.0.1.";
        };
        containerPort = mkOption {
          type = int;
          readOnly = true;
          default = 5432;
          description = "Port postgres listens on inside the container.";
        };
      };
    };

  mkInstanceContainer =
    name: instance:
    let
      idx = subnetIndex instance.port;
    in
    {
      autoStart = true;
      privateNetwork = true;
      hostAddress = containerGateway instance.port;
      localAddress = containerHost instance.port;
      forwardPorts = [
        {
          containerPort = 5432;
          hostPort = instance.port;
          protocol = "tcp";
        }
      ];
      bindMounts."/var/lib/postgresql/${instance.version}" = {
        hostPath = "${cfg.instancesDir}/${name}";
        isReadOnly = false;
      };
      config =
        { config, ... }:
        {
          # nixpkgs evaluates a container as a NixOS system of its own and
          # would import nixpkgs again, without the flake's overlays and
          # config. Give it the host's package set. The read-only module
          # cannot be used here: the container module defines
          # nixpkgs.hostPlatform itself.
          nixpkgs.pkgs = pkgs;

          services.postgresql = {
            enable = true;
            package = pkgs."postgresql_${instance.version}";
            enableTCPIP = true;
            ensureDatabases = instance.databases;
            # NixOS's ensureDBOwnership=true only handles the 1:1
            # case where the user name matches a single database name.
            # *arr services need one user owning multiple DBs (main +
            # log), so the role is created here without ensureDBOwnership
            # and ownership is assigned via ExecStartPost below.
            ensureUsers = [
              {
                name = instance.owner;
              }
            ];
            extensions = map (ext: pkgs."postgresql_${instance.version}".pkgs.${ext}) instance.extensions;
            # ZFS already provides atomic block writes via copy-on-write, so
            # postgres's torn-page protection is redundant overhead. Disabling
            # it cuts WAL volume by ~50%. wal_init_zero/wal_recycle pre-zero
            # and recycle WAL segments on the assumption that overwriting
            # in-place is cheap — on COW that's never true (each "overwrite"
            # is a new block).
            settings = {
              full_page_writes = false;
              wal_init_zero = false;
              wal_recycle = false;
            };
            authentication = ''
              # Allow the host (and only the host) to connect without password
              # over the private veth network. The container is unreachable
              # from anywhere else (privateNetwork + no external routing).
              host all all 10.233.${toString idx}.0/24 trust
            '';
          };

          # Grant ownership of every declared database to the instance
          # owner after postgresql-setup.service finishes ensureDatabases
          # and ensureUsers. ALTER DATABASE OWNER is idempotent so this
          # is safe to re-run on every activation. Pattern borrowed from
          # upstream services.immich, which uses the same hook to ALTER
          # SCHEMA public ownership after setup.
          systemd.services.postgresql-setup.serviceConfig.ExecStartPost =
            let
              sqlFile = pkgs.writeText "${name}-grant-ownership.sql" (
                lib.concatMapStringsSep "\n" (
                  db: ''ALTER DATABASE "${db}" OWNER TO "${instance.owner}";''
                ) instance.databases
              );
            in
            [
              ''${lib.getExe' config.services.postgresql.package "psql"} -d postgres -f "${sqlFile}"''
            ];

          networking.firewall.allowedTCPPorts = [ 5432 ];
          system.stateVersion = "26.05";
        };
    };

in
{
  options.theonecfg.services.postgres = {
    enable = mkEnableOption "per-service postgres instances (one NixOS container per instance)";
    instancesDir = mkOption {
      type = str;
      default = "/var/lib/postgres-instances";
      description = ''
        Parent directory under which each instance's data lives at
        ''${instancesDir}/<instance-name>. Under /var/lib/ it is named in
        theonecfg.storage.persistence.paths, so that a host whose root
        is emptied at boot keeps it.
      '';
    };
    instances = mkOption {
      type = attrsOf (submodule instanceModule);
      default = { };
      description = "Map of service name -> postgres instance settings.";
    };
  };

  config = mkIf cfg.enable {
    containers = mapAttrs' (
      name: instance: nameValuePair "postgres-${name}" (mkInstanceContainer name instance)
    ) cfg.instances;

    systemd.tmpfiles.rules = [
      # Parent directory for all per-service postgres data dirs.
      "d ${cfg.instancesDir} 0755 root root - -"
    ]
    ++ lib.attrsets.mapAttrsToList (
      name: _:
      # postgres uid/gid is stable across NixOS hosts and containers
      # (defined in nixos/modules/misc/ids.nix as 71). Looking it up via
      # config.ids keeps the module robust if upstream ever renumbers.
      "d ${cfg.instancesDir}/${name} 0700 ${toString config.ids.uids.postgres} ${toString config.ids.gids.postgres} - -"
    ) cfg.instances;

    theonecfg.storage.persistence.paths.postgres.directories = mkDefault (
      [ "/var/lib/nixos-containers" ] ++ filter (hasPrefix "/var/lib/") [ cfg.instancesDir ]
    );
  };
}
