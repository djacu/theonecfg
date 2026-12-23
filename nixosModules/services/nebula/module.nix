{
  config,
  lib,
  pkgs,
  theonecfg,
  ...
}:
let

  inherit (lib.attrsets)
    optionalAttrs
    ;

  inherit (lib.lists)
    count
    optional
    optionals
    ;

  inherit (lib.modules)
    mkDefault
    mkForce
    mkIf
    mkMerge
    ;

  inherit (lib.options)
    literalExpression
    mkEnableOption
    mkOption
    ;

  inherit (lib.types)
    bool
    package
    path
    str
    ;

  cfg = config.theonecfg.services.nebula;

  # The network's name fixes the unit (nebula@homelab.service), the tun
  # device (nebula.homelab) and the service user (nebula-homelab).
  network = "homelab";

  port = 4242;

  # Certificate fingerprints (SHA-256, hex) of revoked certificates.
  blocklist = [ ];

in
{
  options.theonecfg.services.nebula = {
    enable = mkEnableOption "membership of the homelab Nebula mesh";

    caFile = mkOption {
      type = path;
      default = ./pki/ca.crt;
      description = "Certificate of the mesh's certificate authority.";
    };

    certFile = mkOption {
      type = path;
      default = ./pki + "/${config.networking.hostName}.crt";
      defaultText = literalExpression ''./pki + "/''${config.networking.hostName}.crt"'';
      description = ''
        This host's certificate, signed by the certificate authority. See
        docs/runbooks/nebula-certificates.md.
      '';
    };

    keyFile = mkOption {
      type = str;
      description = ''
        Path of this host's private key on the running system. Set from
        the sops secret nebula/host-key when theonecfg.services.sops is
        enabled.
      '';
    };

    isLighthouse = mkOption {
      type = bool;
      default = false;
      description = ''
        Whether this host is the lighthouse: the member with a public
        address that tells the others where to find each other, and that
        relays traffic for members that cannot reach each other directly.
      '';
    };

    lighthouse = {
      meshAddress = mkOption {
        type = str;
        default = theonecfg.knownHosts.magnetite.meshAddress;
        defaultText = literalExpression "theonecfg.knownHosts.magnetite.meshAddress";
        description = "Mesh address of the lighthouse.";
      };

      publicAddress = mkOption {
        type = str;
        default = theonecfg.knownHosts.magnetite.publicAddress;
        defaultText = literalExpression "theonecfg.knownHosts.magnetite.publicAddress";
        description = "Public address members dial to reach the lighthouse.";
      };
    };

    certMetrics = mkOption {
      type = package;
      readOnly = true;
      description = ''
        A directory with one file, nebula_certs.prom, that gives the end
        of validity of every certificate in ./pki as a Prometheus metric.
        The node exporter's textfile collector reads it.
      '';
    };

    gateway = {
      enable = mkEnableOption "routing between the mesh and the home LAN, for members in the group admin";

      lanInterface = mkOption {
        type = str;
        description = "Interface of this host on the home LAN.";
      };
    };

    roaming.enable = mkEnableOption ''
      the settings of a member that moves between networks: a random listen
      port, a route to the home LAN through the mesh, and Nebula started by
      hand instead of at boot
    '';

    lan = {
      subnet = mkOption {
        type = str;
        default = "10.0.10.0/24";
        description = "The home LAN.";
      };

      gatewayMeshAddress = mkOption {
        type = str;
        default = theonecfg.knownHosts.scheelite.meshAddress;
        defaultText = literalExpression "theonecfg.knownHosts.scheelite.meshAddress";
        description = "Mesh address of the member that routes to the home LAN.";
      };

      dns = mkOption {
        type = str;
        default = "10.0.10.111";
        description = ''
          Resolver on the home LAN. A roaming member asks it first while
          Nebula runs.
        '';
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      assertions = [
        {
          # Only a path is checked. A string can point into a derivation's
          # output, and checking that would build it during evaluation.
          assertion = !(builtins.isPath cfg.certFile) || builtins.pathExists cfg.certFile;
          message = "theonecfg.services.nebula: no certificate at ${toString cfg.certFile}. Sign one, see docs/runbooks/nebula-certificates.md.";
        }
        {
          assertion =
            count (role: role) [
              cfg.isLighthouse
              cfg.gateway.enable
              cfg.roaming.enable
            ] <= 1;
          message = "theonecfg.services.nebula: at most one of isLighthouse, gateway.enable and roaming.enable can be set.";
        }
        {
          # Both roles depend on rules the firewall puts in place. Without
          # it a gateway forwards everything.
          assertion = !(cfg.gateway.enable || cfg.roaming.enable) || config.networking.firewall.enable;
          message = "theonecfg.services.nebula: gateway.enable and roaming.enable need networking.firewall.enable.";
        }
      ]
      # Nebula refuses to start on an entry that is not a fingerprint, and
      # the unit then restarts without end.
      ++ map (entry: {
        assertion = builtins.match "[0-9a-f]{64}" entry != null;
        message = "theonecfg.services.nebula: blocklist entry \"${entry}\" is not a certificate fingerprint (64 lowercase hex digits).";
      }) blocklist;

      services.nebula.networks.${network} = {
        enable = true;
        ca = cfg.caFile;
        cert = cfg.certFile;
        key = cfg.keyFile;

        isLighthouse = cfg.isLighthouse;
        isRelay = cfg.isLighthouse;
        lighthouses = optionals (!cfg.isLighthouse) [ cfg.lighthouse.meshAddress ];
        relays = optionals (!cfg.isLighthouse) [ cfg.lighthouse.meshAddress ];
        staticHostMap = optionalAttrs (!cfg.isLighthouse) {
          ${cfg.lighthouse.meshAddress} = [ "${cfg.lighthouse.publicAddress}:${toString port}" ];
        };

        # Set for every role. Left unset, the upstream module gives a
        # member that is neither lighthouse nor relay a random port. Zero
        # asks for a random one, which Nebula recommends for a member that
        # moves between networks. A default only: two members behind one
        # router that keeps UDP source ports need different ports, and the
        # second sets its own on the upstream option.
        listen.port = mkDefault (if cfg.roaming.enable then 0 else port);

        firewall.outbound = [
          {
            port = "any";
            proto = "any";
            host = "any";
          }
        ]
        # A rule without local_cidr covers this host's mesh address only,
        # outbound as well as inbound. What the LAN side sends to a member
        # (a service's reply, a LAN host's answer) carries a LAN source
        # and would pass only while Nebula still tracks the connection it
        # belongs to. An idle ssh session then stalls when the server
        # speaks first. New connections from the LAN to the mesh are
        # stopped by the kernel's forward policy below, not here.
        ++ optional cfg.gateway.enable {
          port = "any";
          proto = "any";
          host = "any";
          local_cidr = cfg.lan.subnet;
        };
        # One definition. Nebula takes the rules in list order, and two
        # definitions would merge in an order this module does not control.
        # The lighthouse admits nothing: it only introduces and relays.
        firewall.inbound =
          optionals (!cfg.isLighthouse) [
            {
              port = "any";
              proto = "any";
              group = "admin";
            }
          ]
          # Traffic for the LAN is checked against the rules that name its
          # range, and against no other.
          ++ optional cfg.gateway.enable {
            port = "any";
            proto = "any";
            group = "admin";
            local_cidr = cfg.lan.subnet;
          };

        settings = {
          pki.blocklist = blocklist;
        }
        // optionalAttrs (!cfg.isLighthouse) {
          punchy = {
            punch = true;
            respond = true;
          };
        };
      };

      theonecfg.services.nebula.certMetrics =
        pkgs.runCommand "nebula-cert-metrics"
          {
            nativeBuildInputs = [
              config.services.nebula.networks.${network}.package
              pkgs.jq
            ];
          }
          ''
            mkdir $out
            for crt in ${./pki}/*.crt; do
              nebula-cert print -json -path "$crt" \
                | jq -r '.[] | "\(.details.name) \(.details.notAfter)"'
            done | while read -r name notAfter; do
              echo "nebula_cert_not_after_seconds{name=\"$name\"} $(date -d "$notAfter" +%s)"
            done > $out/nebula_certs.prom
          '';

      # The upstream module does not put nebula on the path. `nebula ctl`
      # shows whether a tunnel is direct or relayed.
      environment.systemPackages = [ config.services.nebula.networks.${network}.package ];
    }

    (mkIf cfg.gateway.enable {
      # Traffic from the mesh leaves for the LAN with this host's LAN
      # address as its source, so no LAN host needs a route to the mesh.
      # This also turns IPv4 forwarding on.
      networking.nat = {
        enable = true;
        internalInterfaces = [ "nebula.${network}" ];
        externalInterface = cfg.gateway.lanInterface;
      };

      # networking.nat turns forwarding on for every interface of the
      # host, and its chain holds accept rules only: mesh to LAN, and
      # replies. With the policy at drop those rules are the whole list,
      # so nothing is forwarded between the LAN, the mesh and any other
      # network this host has, such as a container's.
      #
      # Nothing sets the policy back. The firewall runs its stop commands
      # on every reload, so a reset there would open forwarding for a
      # moment each time, and for as long as the firewall is stopped.
      # Stopped, this host forwards nothing. A host that gives up the
      # gateway role keeps the policy until it reboots.
      networking.firewall.extraCommands = "ip46tables -w -P FORWARD DROP";
    })

    (mkIf cfg.roaming.enable {
      # The metric is higher than that of any route NetworkManager adds,
      # so at home the LAN is reached directly and not through the tunnel.
      services.nebula.networks.${network}.settings.tun.unsafe_routes = [
        {
          route = cfg.lan.subnet;
          via = cfg.lan.gatewayMeshAddress;
          metric = 2000;
        }
      ];

      # Nebula sends a handshake to every address it knows for a member,
      # and away from home the LAN route above makes a home member's LAN
      # address reachable through the gateway. The first answer wins, so
      # the tunnel to that member can end up inside the tunnel to the
      # gateway, where full-size packets are lost. Nebula's own packets
      # are therefore kept out of its own tunnel. At home they leave by
      # the local interface and this rule does not see them.
      networking.firewall.extraCommands = ''
        iptables -w -D OUTPUT -o nebula.${network} -m owner --uid-owner ${
          config.services.nebula.networks.${network}.user
        } -j DROP 2>/dev/null || true
        iptables -w -A OUTPUT -o nebula.${network} -m owner --uid-owner ${
          config.services.nebula.networks.${network}.user
        } -j DROP
      '';
      networking.firewall.extraStopCommands = ''
        iptables -w -D OUTPUT -o nebula.${network} -m owner --uid-owner ${
          config.services.nebula.networks.${network}.user
        } -j DROP 2>/dev/null || true
      '';

      # Not started at boot. `systemctl start nebula@homelab` starts it
      # and `systemctl stop nebula@homelab` stops it.
      systemd.services."nebula@${network}".wantedBy = mkForce [ ];

      # openresolv lists the entries named here first and every other by
      # name. With this the LAN resolver is asked first, and the local
      # network's own resolvers stay behind it for when the mesh is down.
      networking.resolvconf.extraConfig = "interface_order='lo lo[0-9]* nebula'";

      # Registers the LAN resolver while Nebula runs and removes it when
      # Nebula stops.
      systemd.services.nebula-lan-dns = {
        description = "LAN resolver while Nebula runs";
        wantedBy = [ "nebula@${network}.service" ];
        bindsTo = [ "nebula@${network}.service" ];
        after = [ "nebula@${network}.service" ];
        path = [ config.networking.resolvconf.package ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = "printf 'nameserver %s\\n' ${cfg.lan.dns} | resolvconf -a nebula.${network}";
        preStop = "resolvconf -d nebula.${network}";
      };
    })

    (mkIf config.theonecfg.services.monitoring.node-exporter.enable {
      services.prometheus.exporters.node.extraFlags = [
        "--collector.textfile.directory=${cfg.certMetrics}"
      ];
    })

    (mkIf config.theonecfg.services.monitoring.prometheus.enable {
      # Nothing sends this anywhere. It shows on the Alerts page of
      # Prometheus.
      services.prometheus.rules = [
        (builtins.toJSON {
          groups = [
            {
              name = "nebula";
              rules = [
                {
                  alert = "NebulaCertificateExpiring";
                  expr = "nebula_cert_not_after_seconds - time() < 30 * 86400";
                  annotations.summary = "The Nebula certificate {{ $labels.name }} ends within 30 days.";
                }
              ];
            }
          ];
        })
      ];
    })

    (mkIf config.theonecfg.services.sops.enable {
      sops.secrets."nebula/host-key" = {
        owner = config.services.nebula.networks.${network}.user;
        restartUnits = [ "nebula@${network}.service" ];
      };
      theonecfg.services.nebula.keyFile = mkDefault config.sops.secrets."nebula/host-key".path;
    })
  ]);
}
