{
  config,
  lib,
  theonecfg,
  ...
}:
let

  inherit (lib.attrsets)
    optionalAttrs
    ;

  inherit (lib.lists)
    optionals
    ;

  inherit (lib.modules)
    mkDefault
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
        # member that is neither lighthouse nor relay a random port.
        listen.port = port;

        firewall.outbound = [
          {
            port = "any";
            proto = "any";
            host = "any";
          }
        ];
        # One definition. Nebula takes the rules in list order, and two
        # definitions would merge in an order this module does not control.
        # The lighthouse admits nothing: it only introduces and relays.
        firewall.inbound = optionals (!cfg.isLighthouse) [
          {
            port = "any";
            proto = "any";
            group = "admin";
          }
        ];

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

      # The upstream module does not put nebula on the path. `nebula ctl`
      # shows whether a tunnel is direct or relayed.
      environment.systemPackages = [ config.services.nebula.networks.${network}.package ];
    }

    (mkIf config.theonecfg.services.sops.enable {
      sops.secrets."nebula/host-key" = {
        owner = config.services.nebula.networks.${network}.user;
        restartUnits = [ "nebula@${network}.service" ];
      };
      theonecfg.services.nebula.keyFile = mkDefault config.sops.secrets."nebula/host-key".path;
    })
  ]);
}
