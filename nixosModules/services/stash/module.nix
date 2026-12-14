{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (lib.lists) filter;
  inherit (lib.modules) mkDefault mkIf mkMerge;
  inherit (lib.options) mkEnableOption mkOption;
  inherit (lib.strings) hasPrefix;
  inherit (lib.types)
    bool
    listOf
    int
    nullOr
    str
    submodule
    ;

  cfg = config.theonecfg.services.stash;

  jsonFormat = pkgs.formats.json { };

  stashApikeySplice = pkgs.writeShellApplication {
    name = "stash-apikey-splice";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.yq-go
    ];
    text = ''

      config="${cfg.dataDir}/config.yml"

      if [ ! -f "$config" ]; then
        echo "stash config.yml not found at $config" >&2
        exit 1
      fi

      ${lib.optionalString (cfg.apiKeyFile != null) ''
        if [ ! -r "${cfg.apiKeyFile}" ]; then
          echo "stash apikey file not readable: ${cfg.apiKeyFile}" >&2
          exit 1
        fi
        NEW_KEY="$(tr -d '\r\n' < "${cfg.apiKeyFile}")" \
          yq -i '.api_key = strenv(NEW_KEY)' "$config"
      ''}

      ${lib.concatMapStringsSep "\n" (b: ''
        if [ ! -r "${b.apiKeyFile}" ]; then
          echo "stash apikey file not readable: ${b.apiKeyFile} (stash_boxes[${b.name}])" >&2
          exit 1
        fi
        NEW_KEY="$(tr -d '\r\n' < "${b.apiKeyFile}")" \
          yq -i \
          '(.stash_boxes[] | select(.name == "${b.name}") | .apikey) = strenv(NEW_KEY)' \
          "$config"
      '') cfg.stashBoxes}

      chown stash:media "$config"
      chmod 0600 "$config"
    '';
  };

  # Stash 0.32 runs an API Identify with exactly the options in the
  # request: the defaults saved in its Identify dialog only fill in that
  # dialog (task_identify.go hands the request's options to the job).
  identifyInput = jsonFormat.generate "stash-identify-input.json" (
    {
      sources = map (b: {
        source = {
          stash_box_endpoint = b.endpoint;
        };
      }) cfg.stashBoxes;
    }
    // cfg.scheduledMaintenance.identify
  );

  simpleBody =
    mutation:
    builtins.toJSON {
      query = "mutation { ${mutation} }";
    };

  # Every generate flag on ScanMetadataInput/GenerateMetadataInput is a
  # nullable Boolean with no schema default, and Stash's manager structs
  # take plain bools -- an omitted flag arrives as false. `input: {}` is
  # therefore not "Stash's defaults", it is "generate nothing", and a scene
  # scanned that way is created with no cover. Jellyfin's Stash plugin asks
  # for the scene's screenshot, Stash answers a coverless scene with its
  # placeholder SVG, and the library ends up with poster.svg cards that
  # render blank.
  #
  # metadataGenerate skips scenes that already have a cover unless
  # `overwrite` is set (GenerateCoverTask.required -> !hasCover), so the
  # generate pass backfills the gap without redoing existing covers.
  scanBody = simpleBody "metadataScan(input: { scanGenerateCovers: true })";
  autoTagBody = simpleBody "metadataAutoTag(input: {})";
  generateBody = simpleBody "metadataGenerate(input: { covers: true })";
  cleanBody = simpleBody "metadataClean(input: { dryRun: false })";

  stashMaintenance = pkgs.writeShellApplication {
    name = "stash-maintenance";
    runtimeInputs = [
      pkgs.curl
      pkgs.jq
      pkgs.coreutils
    ];
    # SC2016: the GraphQL queries and jq programs contain `$name`-style
    # GraphQL and jq variables, not bash ones. Keeping them in single
    # quotes so bash passes them literally is intentional.
    excludeShellChecks = [ "SC2016" ];
    text = ''
      # errexit is off inside $(...) without this, so a failed request in
      # gql or tag_id would not stop the script.
      shopt -s inherit_errexit

      if [ ! -r "${toString cfg.apiKeyFile}" ]; then
        echo "stash API key not readable: ${toString cfg.apiKeyFile}" >&2
        exit 1
      fi
      apikey="$(tr -d '\r\n' < "${toString cfg.apiKeyFile}")"
      endpoint="http://127.0.0.1:${toString cfg.port}/graphql"

      gql() {
        local response
        response="$(curl -fsS --max-time 30 -X POST "$endpoint" \
          -H "Content-Type: application/json" \
          -H "ApiKey: $apikey" \
          -d "$1")"
        if jq -e '.errors' <<< "$response" >/dev/null 2>&1; then
          echo "  GraphQL error: $response" >&2
          return 1
        fi
        printf '%s\n' "$response"
      }

      post() {
        local label="$1" body="$2" response
        echo "Triggering: $label"
        response="$(gql "$body")"
        echo "  Job ID: $(jq -r '.data | to_entries[0].value' <<< "$response")"
      }

      # Identify takes its skip tags by id; the Nix input names them.
      # Each name is looked up, and created if missing.
      tag_id() {
        local id
        id="$(gql "$(jq -n --arg name "$1" '{
          query: "query($name: String!) { findTags(tag_filter: {name: {value: $name, modifier: EQUALS}}) { tags { id } } }",
          variables: {name: $name}
        }')" | jq -r '.data.findTags.tags[0].id // empty')"
        if [ -z "$id" ]; then
          id="$(gql "$(jq -n --arg name "$1" '{
            query: "mutation($name: String!) { tagCreate(input: {name: $name}) { id } }",
            variables: {name: $name}
          }')" | jq -r '.data.tagCreate.id')"
        fi
        printf '%s\n' "$id"
      }

      tag_ids='{}'
      while IFS= read -r name; do
        [ -n "$name" ] || continue
        id="$(tag_id "$name")"
        tag_ids="$(jq --arg name "$name" --arg id "$id" '. + {($name): $id}' <<< "$tag_ids")"
      done <<< "$(jq -r '[.. | objects | (.skipMultipleMatchTag, .skipSingleNamePerformerTag) | strings] | unique[]' ${identifyInput})"

      identifyBody="$(jq --argjson ids "$tag_ids" '{
        query: "mutation($input: IdentifyMetadataInput!) { metadataIdentify(input: $input) }",
        variables: {input: walk(
          if type == "object" then
            with_entries(
              if (.key == "skipMultipleMatchTag" or .key == "skipSingleNamePerformerTag") and (.value | type) == "string"
              then .value = $ids[.value]
              else .
              end)
          else . end)}
      }' ${identifyInput})"

      post "scan"     '${scanBody}'
      post "identify" "$identifyBody"
      post "autotag"  '${autoTagBody}'
      post "generate" '${generateBody}'
      post "clean"    '${cleanBody}'

      echo "All maintenance tasks queued. Stash executes them serially via its internal task queue."
    '';
  };

  stashType = submodule {
    options = {
      path = mkOption { type = str; };
      excludevideo = mkOption {
        type = bool;
        default = false;
      };
      excludeimage = mkOption {
        type = bool;
        default = false;
      };
    };
  };
  stashBoxType = submodule {
    options = {
      name = mkOption { type = str; };
      endpoint = mkOption { type = str; };
      apiKeyFile = mkOption { type = str; };
    };
  };
in
{
  options.theonecfg.services.stash = {
    enable = mkEnableOption "Stash media organizer";
    domain = mkOption {
      type = str;
      default = "stash.${config.theonecfg.networking.lanDomain}";
    };
    port = mkOption {
      type = int;
      default = 9999;
    };
    dataDir = mkOption {
      type = str;
      default = "/var/lib/stash";
    };
    stashes = mkOption {
      type = listOf stashType;
      default = [ ];
    };
    stashBoxes = mkOption {
      type = listOf stashBoxType;
      default = [ ];
    };
    apiKeyFile = mkOption {
      type = nullOr str;
      default = null;
      description = ''
        Path to a file containing Stash's own API key. When set, the key is
        spliced into config.yml on every restart, overriding Stash's
        auto-generated key. Used by other services (e.g. Stasharr) to
        authenticate against Stash's REST/GraphQL API.
      '';
    };
    scheduledMaintenance = {
      enable = mkEnableOption "Daily Stash library maintenance (scan + identify + auto tag + generate + clean)";
      schedule = mkOption {
        type = str;
        default = "*-*-* 03:00:00";
        description = ''
          systemd OnCalendar expression for when the maintenance pipeline fires.
          Default is 03:00 local time, daily.
        '';
      };
      identify = mkOption {
        type = jsonFormat.type;
        default = { };
        description = ''
          Input for the nightly Identify, with the key names of Stash's
          `IdentifyMetadataInput`. Without `sources`, every entry in
          `stashBoxes` is used, in order. `skipMultipleMatchTag` and
          `skipSingleNamePerformerTag` take tag names: the job looks each
          one up, creates it if missing, and sends its id.
        '';
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      services.stash = {
        enable = true;
        dataDir = cfg.dataDir;
        user = "stash";
        group = "media";
        mutableSettings = true;
        # Upstream's setup script unconditionally string-interpolates
        # `${cfg.passwordFile}` into bash, so passwordFile=null (the
        # documented "no local auth" default) crashes Nix evaluation.
        # Set username + empty-content passwordFile to satisfy the
        # assertion AND the interpolation; the renderer's
        # `with(select($password != ""))` guard skips writing the
        # password field, so config.yml ends up with no usable local
        # login. Caddy + kanidm forward_auth gates access instead.
        username = "admin";
        passwordFile = pkgs.writeText "stash-no-local-auth" "";
        jwtSecretKeyFile = config.sops.secrets."stash/jwt-secret".path;
        sessionStoreKeyFile = config.sops.secrets."stash/session-store-key".path;
        settings = {
          host = "127.0.0.1";
          port = cfg.port;
          stash = map (s: { inherit (s) path excludevideo excludeimage; }) cfg.stashes;
          stash_boxes = map (b: {
            inherit (b) name endpoint;
            apikey = "@APIKEY_${b.name}@";
          }) cfg.stashBoxes;
        }
        // lib.optionalAttrs (cfg.apiKeyFile != null) {
          api_key = "@APIKEY_STASH@";
        };
      };

      users.users.stash.extraGroups = [ "media" ];

      # Upstream's tmpfiles rule for dataDir is type `d` (create-with-
      # owner), which only sets ownership on creation. When dataDir is
      # a ZFS dataset created out-of-band (root-owned by `zfs create`),
      # tmpfiles sees an existing dir and skips ownership; Stash's
      # ExecStartPre then can't write to it. `z` adjusts ownership on
      # every switch.
      systemd.tmpfiles.rules = [
        "z ${cfg.dataDir} 0755 stash media - -"
      ];

      systemd.services.stash.serviceConfig.ExecStartPre = lib.mkAfter [
        "+${stashApikeySplice}/bin/stash-apikey-splice"
      ];

      systemd.services.stash.unitConfig.RequiresMountsFor = map (s: s.path) cfg.stashes;

      sops.secrets = {
        "stash/jwt-secret".owner = "stash";
        "stash/session-store-key".owner = "stash";
      };

      assertions = [
        {
          assertion = !cfg.scheduledMaintenance.enable || cfg.apiKeyFile != null;
          message = "theonecfg.services.stash.scheduledMaintenance.enable requires apiKeyFile to be set (Stash's GraphQL mutations refuse requests without an ApiKey header).";
        }
      ];

      systemd.timers.stash-maintenance = mkIf cfg.scheduledMaintenance.enable {
        description = "Daily Stash library maintenance";
        wantedBy = [ "timers.target" ];
        timerConfig = {
          OnCalendar = cfg.scheduledMaintenance.schedule;
          Persistent = true;
        };
      };

      systemd.services.stash-maintenance = mkIf cfg.scheduledMaintenance.enable {
        description = "Stash library maintenance: scan + identify + auto tag + generate + clean";
        after = [ "stash.service" ];
        requires = [ "stash.service" ];
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${stashMaintenance}/bin/stash-maintenance";
        };
      };

      theonecfg.storage.persistence.paths.stash.directories = mkDefault (
        filter (hasPrefix "/var/lib/") [ cfg.dataDir ]
      );
    }

    (mkIf config.theonecfg.services.caddy.enable {
      services.caddy.virtualHosts.${cfg.domain}.extraConfig = ''
        import acme_resolvers
        import forward_auth_kanidm
        reverse_proxy 127.0.0.1:${toString cfg.port}
      '';
    })
  ]);
}
