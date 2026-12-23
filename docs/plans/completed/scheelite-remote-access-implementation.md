# scheelite Remote Access (Nebula) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking. Tasks and steps marked **owner** are not for an agent: stop, hand the owner the listed commands, and wait for the reported result.

**Goal:** The owner's laptop and phone reach every scheelite service, and SSH on VLAN 10, from outside the house over a Nebula mesh whose only public endpoint is a DigitalOcean droplet named magnetite.

**Architecture:** One NixOS module, `theonecfg.services.nebula`, wraps `services.nebula.networks.homelab` and covers four roles with three switches: lighthouse (magnetite), LAN gateway (scheelite), plain member (argentite), roaming member (ilmenite). A five-node NixOS VM test exercises the module together with the NixOS firewall and `networking.nat`. The owner signs certificates with a CA whose key is PGP-only in sops. Host keys live in each host's sops file. Certificates are plain files next to the module.

**Tech Stack:** NixOS modules (this repo's conventions), nebula 1.12.0, sops-nix, disko and nixos-anywhere (droplet install), openresolv, NixOS VM tests (`runTheonecfgNixOSTest`), Prometheus node exporter textfile collector.

**Spec:** `docs/plans/completed/scheelite-remote-access.md` (under `docs/plans/active/` while this plan was carried out). Read its main body first. Appendix A (public access for family) is not implemented by this plan. Appendix B is history.

## Global Constraints

- **Actors.** `agent`: repo edits, builds, evals, VM tests, read-only checks. `owner`: anything that needs the YubiKey, sudo, a deploy, the DigitalOcean console, pfSense, or the phone.
- **An agent never** runs `sops` against a file under `secrets/` (no decrypt, edit, set or updatekeys), never handles the CA key, never signs a certificate with the real CA (the VM test builds a throwaway CA inside a derivation), and never runs `nixos-rebuild switch|boot|test`, `nixos-anywhere` or `home-manager switch`. Sudo cannot run through the Claude Code `!` runner, so owner commands go in the owner's own terminal. Owner commands are written for fish.
- **Checking a sops reference:** `nix eval --raw '.#nixosConfigurations.<host>.config.sops.secrets."nebula/host-key".path'`. Building the host proves the key name exists in the file (sops-nix validates it at build time).
- **Branches and PRs.** Phases 0 and 1: `djacu/remote-access-phase-1`. Phases 2 and 3: `djacu/remote-access-phase-2`. Phase 4: `djacu/remote-access-phase-4`. Open the PR when a phase's agent tasks are done and its builds pass. The owner deploys from the branch checkout and merges after the phase's verification task passes.
- **Formatter gate.** Before every commit: `nix fmt <files you touched>` (nixfmt for .nix, mdformat for .md).
- **New files:** `git add -N <file>` right after creating one. Nix cannot see untracked files.
- **Validation.** Host: `nix build --no-link .#nixosConfigurations.<host>.config.system.build.toplevel`. VM test: `nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`. Never `nix flake check`. A build can run longer than ten minutes: send its output to a log file and poll the file.
- **Before a PR merges** (README: the configuration jobsets do not run in CI): `nix run .#theonecfg-verify-hydra-jobset -- ./hydra-jobs/nixos-configurations.nix`, and the same with `./hydra-jobs/home-configurations.nix` when a home module changed. The jobsets see git-tracked files only.
- **Nix commands** use the flake's own packages: `nix shell .#<attr>`. `allowAliases` is false.
- **Module conventions** (CLAUDE.md): `options.theonecfg.<path>.enable = mkEnableOption ...`, `config = mkIf cfg.enable (mkMerge [ ... ])`, `mkEnableOption`/`mkOption` from `lib.options`, `mkIf`/`mkMerge`/`mkDefault` from `lib.modules`. No module sets `nixpkgs.config`, `nixpkgs.overlays` or `nixpkgs.hostPlatform`. Every `module.nix` under `nixosModules/` is imported automatically.
- **Commits.** Subjects use nix attribute paths (`nixosModules.theonecfg.services.nebula: ...`, `nixosConfigurations.magnetite: ...`, `pkgs.theonecfgNixosTests.nebula-mesh: ...`) and file paths for `docs/` and `secrets/`. Plain engineer voice, no em dashes, no bolded lead-ins. A message describes only what is true at that commit. Trailer on every commit: `Assisted-by: Claude Code (<model id>)`. Never `Co-Authored-By`.
- **Fixed values from the spec.** Mesh network `10.10.0.0/24`. magnetite `10.10.0.1`, scheelite `10.10.0.2`, argentite `10.10.0.3`, ilmenite `10.10.0.6`, phone `10.10.0.10`. Reserved and unused here: cassiterite `10.10.0.4`, malachite `10.10.0.5`. LAN `10.0.10.0/24`. AdGuard and Caddy at `10.0.10.111`. Nebula on UDP `4242`. Network name `homelab`, so the unit is `nebula@homelab.service`, the tun device `nebula.homelab` and the service user `nebula-homelab`. Certificate groups `admin` and `edge`. CA name `theonecfg`, `-duration 87600h`. LAN route metric `2000`.
- **nebula 1.12 flag names:** `-networks` and `-unsafe-networks`. `-ip` and `-subnets` are deprecated.
- **Upstream module traps** (read in the pinned module): a member that is neither lighthouse nor relay gets a random port unless `listen.port` is set, and a lighthouse on port 0 only produces a warning. The wrapper sets the port explicitly for every role.
- **magnetite:** `system.stateVersion = "27.05"`, no impermanence, plain ext4 root, `forwardAgent = false` in the host registry.
- **Laptops start Nebula by hand** (owner, 2026-12-21). A roaming member does not start Nebula at boot. `sudo systemctl start nebula@homelab` starts it and `sudo systemctl stop nebula@homelab` stops it. scheelite, argentite and magnetite always run it.
- **Placeholders.** `<PUBLIC_IP>` is magnetite's reserved address at DigitalOcean. Every member, the phone and every `ssh` command dial it, and it is `publicAddress` in the registry. `<DROPLET_IP>`, `<PREFIX>`, `<ANCHOR_IP>` and `<GATEWAY>` are the droplet's own network values and appear only in `nixosConfigurations/magnetite/default.nix`. `<HASH>` is the password hash. All come from Task 6 Step 3.
- **Deploy commands (owner).** Remote (scheelite, magnetite): `nixos-rebuild switch --flake .#<host> --target-host djacu@<address> --sudo --ask-sudo-password`. Local (argentite, ilmenite): `sudo nixos-rebuild switch --flake .#<host>`. Home configuration, on the machine itself: `home-manager switch --flake .#<host>-djacu`. "Every host" in this plan means scheelite, magnetite, argentite and ilmenite.
- **Deploy scheelite from home.** Away from home a deploy to scheelite travels through the mesh, and the switch restarts Nebula. The upstream unit restarts a Nebula that will not start forever, and nothing rolls back. A change that touches Nebula on scheelite (the module, a certificate, the blocklist) is deployed while the owner is at home. magnetite is reached at its public address and can be deployed from anywhere.
- **Out of scope:** public access (spec Appendix A), cassiterite, malachite, Immich and Nextcloud.

## Review Focus

Failure modes the spec implies and that a person using this would hit. Each has a test in the task named.

1. The mesh is unreachable on a roaming laptop (lighthouse down, or the network blocks UDP). The local network's DNS servers must stay in `/etc/resolv.conf` behind AdGuard, and stopping Nebula must remove AdGuard's entry. Task 5.
1. scheelite reboots unattended. Mesh and LAN reachability must return with no manual step. Task 4.
1. A host enables the module with no certificate in `pki/`. Evaluation must fail with a message that names the missing file and the runbook. Task 3.
1. A roaming laptop is back home on VLAN 10 with Nebula running. Traffic for the LAN must leave through the LAN interface, not the tunnel. Task 4.
1. magnetite faces the internet. The owner's ssh config must never forward the gpg or ssh agent to it, and as a mesh member it must reach nothing, even after an intruder gives it a route to the LAN. Tasks 6, 3 and 4.

## File Structure

```
theonecfg/default.nix                                    MODIFY  knownHosts: meshAddress, publicAddress, sshOverMesh, magnetite
nixosModules/services/nebula/module.nix                  CREATE  the wrapper module
nixosModules/services/nebula/pki/ca.crt                  CREATE  (owner) CA certificate
nixosModules/services/nebula/pki/<name>.crt              CREATE  (owner) one per member, the phone included
overlays/nixosTests/nebula-mesh/package.nix              CREATE  VM test, pkgs.theonecfgNixosTests.nebula-mesh
nixosConfigurations/magnetite/default.nix                CREATE  droplet host
nixosConfigurations/magnetite/disko.nix                  CREATE  droplet disk layout
nixosConfigurations/scheelite/default.nix                MODIFY  member, then gateway
nixosModules/profiles/common/module.nix                  MODIFY  SSH passwords off on every host
nixosConfigurations/argentite/default.nix                MODIFY  sops and member
nixosConfigurations/ilmenite/default.nix                 MODIFY  sops and roaming member
homeModules/users/djacu/programs/gpg/module.nix          MODIFY  ssh HostName from the mesh address
nixosModules/users/djacu/module.nix                      MODIFY  second authorized key
nixosModules/services/monitoring/prometheus/module.nix   untouched; the rule is set from the nebula module
secrets/.sops.yaml                                       MODIFY  recipients and creation rules
secrets/{nebula-ca,magnetite,argentite,ilmenite}.yaml    CREATE  (owner)
secrets/scheelite.yaml                                   MODIFY  (owner) one new key
docs/reference/ores.md                                   MODIFY  magnetite row
docs/runbooks/nebula-certificates.md                     CREATE
docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md  CREATE
docs/plans/active/scheelite-remote-access.md             ADD to git (Task 1)
docs/plans/active/scheelite-remote-access-implementation.md  ADD to git (Task 1)
```

Host registry shape after this plan (`knownHosts` in `theonecfg/default.nix`):

```nix
<host> = {
  type = "desktop" | "laptop" | "server" | "virtual" | "live";
  forwardAgent = true | false;
  meshAddress = "10.10.0.N";      # optional, mesh members only
  publicAddress = "A.B.C.D";      # optional, magnetite only
  sshOverMesh = true;             # optional, argentite and ilmenite
};
```

______________________________________________________________________

## Phase 0: groundwork

### Task 1: Branch, and the two documents in git (agent)

**Files:**

- Add: `docs/plans/active/scheelite-remote-access.md`

- Add: `docs/plans/active/scheelite-remote-access-implementation.md`

- [x] **Step 1:** `git switch -c djacu/remote-access-phase-1` from an up to date `main`.

- [x] **Step 2:** `nix fmt docs/plans/active/scheelite-remote-access.md docs/plans/active/scheelite-remote-access-implementation.md`

- [x] **Step 3:** Commit both files. Subject: `docs/plans/active: scheelite remote access design and implementation plan`. Body: one sentence on what the two files are, then `Closes #39`.

### Task 2: The `10.10.0.0/24` check (owner, agent)

The mesh address is baked into every certificate. This comes before the first signature.

- [x] **Step 1 (owner):** In the pfSense web UI, read the subnet of every interface and VLAN (Status → Interfaces), and the tunnel network of any VPN configured there (VPN menu).
- [x] **Step 2 (owner):** Report whether any of them overlaps `10.10.0.0/24`.

Expected: none overlaps. If one does, stop. The address plan in the spec has to change before anything is signed.

Result, 2026-12-21: the owner read pfSense and nothing overlaps.

- [x] **Step 3 (agent):** Record the result and the date in the spec: open item 3 and assumption 6. Done on 2026-12-21, before the documents were first committed, so it needs no commit of its own.

The droplet has a private address of its own that needs the same check. That one is Task 6 Step 3.

______________________________________________________________________

## Phase 1: CA, magnetite, scheelite and argentite on the mesh

### Task 3: Module core and the VM test (agent)

**Files:**

- Create: `nixosModules/services/nebula/module.nix`
- Create: `overlays/nixosTests/nebula-mesh/package.nix`
- Modify: `theonecfg/default.nix` (add `meshAddress` to scheelite `"10.10.0.2"`, argentite `"10.10.0.3"`, ilmenite `"10.10.0.6"`)

**Interfaces:**

- Produces, for every later task:

```nix
options.theonecfg.services.nebula = {
  enable                  # mkEnableOption
  caFile                  # path, default ./pki/ca.crt
  certFile                # path, default ./pki + "/${config.networking.hostName}.crt"
  keyFile                 # str, no default; set from sops when theonecfg.services.sops.enable
  isLighthouse            # bool, default false: lighthouse and relay
  lighthouse.meshAddress  # str, default theonecfg.knownHosts.magnetite.meshAddress
  lighthouse.publicAddress# str, default theonecfg.knownHosts.magnetite.publicAddress
  gateway.enable          # mkEnableOption (Task 4)
  gateway.lanInterface    # str, no default (Task 4)
  roaming.enable          # mkEnableOption (Tasks 4 and 5)
  lan.subnet              # str, default "10.0.10.0/24"
  lan.gatewayMeshAddress  # str, default theonecfg.knownHosts.scheelite.meshAddress
  lan.dns                 # str, default "10.0.10.111"
};
```

- Produces: the VM test attribute `pkgs.theonecfgNixosTests.nebula-mesh`, with nodes `lighthouse`, `router`, `gateway`, `lanhost`, `roamer`.

As built (2026-12-21): each option was declared in the task whose test first exercises it. Task 3 declares `enable`, `caFile`, `certFile`, `keyFile`, `isLighthouse` and `lighthouse.*`. Task 4 adds `gateway.*`, `roaming.enable`, `lan.subnet`, `lan.gatewayMeshAddress` and the one-role assertion. Task 5 adds `lan.dns`. The test nodes also set `networking.useDHCP = false`, and the test has one more line than shown here: the roamer fetches the gateway's page over the mesh before the lighthouse is shown to be refused.

- [x] **Step 1: Write the failing test**

`overlays/nixosTests/nebula-mesh/package.nix`. The function takes `lib`, `nebula`, `runCommand`, `runTheonecfgNixOSTest`. Test PKI, built once:

```nix
mesh = {
  lighthouse = "10.10.0.1";
  gateway = "10.10.0.2";
  roamer = "10.10.0.10";
};
lanSubnet = "192.168.2.0/24"; # the test framework's VLAN 2

pki = runCommand "nebula-mesh-test-pki" { nativeBuildInputs = [ nebula ]; } ''
  mkdir $out && cd $out
  nebula-cert ca -name test -duration 87600h
  nebula-cert sign -name lighthouse -networks ${mesh.lighthouse}/24 -groups edge
  nebula-cert sign -name gateway -networks ${mesh.gateway}/24 -groups admin -unsafe-networks ${lanSubnet}
  nebula-cert sign -name roamer -networks ${mesh.roamer}/24 -groups admin
'';

member = name: {
  enable = true;
  caFile = "${pki}/ca.crt";
  certFile = "${pki}/${name}.crt";
  keyFile = "${pki}/${name}.key";
};
```

Nodes (VLAN 1 is the internet, VLAN 2 is the home LAN):

| Node         | `virtualisation.vlans` | Config                                                                                                                                                                             |
| ------------ | ---------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `lighthouse` | `[ 1 ]`                | `theonecfg.services.nebula = member "lighthouse" // { isLighthouse = true; }`                                                                                                      |
| `router`     | `[ 1 2 ]`              | `networking.nat` with `externalInterface = "eth1"`, `internalInterfaces = [ "eth2" ]`. No Nebula                                                                                   |
| `gateway`    | `[ 2 ]`                | default route via the router's VLAN 2 address; nginx on port 80 answering `gateway`; TCP 80 open in the firewall; `member "gateway"` plus `lighthouse.{meshAddress,publicAddress}` |
| `lanhost`    | `[ 2 ]`                | default route via the router; nginx on port 80 answering `lanhost`; TCP 80 open. No Nebula                                                                                         |
| `roamer`     | `[ 1 ]`                | `member "roamer"` plus `lighthouse.{meshAddress,publicAddress}`                                                                                                                    |

`lighthouse.publicAddress` is `nodes.lighthouse.networking.primaryIPAddress`. Leave `networking.firewall.enable` at its default (on) on every node, and put `curl` in `environment.systemPackages` on every node. Each nginx answers with `return 200 '<name>\n'` on its default virtual host.

`testScript`, this task's part:

```python
from datetime import timedelta

start_all()
for m in (lighthouse, gateway, roamer):
    m.wait_for_unit("nebula@homelab.service")

# Members reach each other over the mesh, in both directions.
roamer.wait_until_succeeds("ping -c1 -W2 10.10.0.2", timeout=timedelta(seconds=60))
gateway.succeed("ping -c1 -W2 10.10.0.10")

# Fixed port for members that stay put; a lighthouse always needs one.
lighthouse.succeed("ss -lun | grep -q ':4242 '")
gateway.succeed("ss -lun | grep -q ':4242 '")

# The lighthouse holds a certificate no rule admits.
lighthouse.fail("ping -c1 -W2 10.10.0.2")
lighthouse.fail("ping -c1 -W2 10.10.0.10")
lighthouse.fail("curl -sf --max-time 4 http://10.10.0.2/")

# The query the owner's checks use (Tasks 15 and 19) works as root.
roamer.succeed(
    "nebula ctl -socket /run/nebula/homelab/ctl.sock print-tunnel -json 10.10.0.2"
    " | tr -d ' \\n' | grep -q '\"currentRemote\":'"
)
```

Durations are `timedelta` values, as in `overlays/nixosTests/fprintd-lid/package.nix`. A bare number is deprecated at the pin.

- [x] **Step 2: Run it and see it fail**

Run: `git add -N overlays/nixosTests/nebula-mesh/package.nix && nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`
Expected: evaluation error, `The option 'theonecfg.services.nebula' does not exist`.

- [x] **Step 3: Implement the module**

`nixosModules/services/nebula/module.nix`, arguments `{ config, lib, theonecfg, ... }`. Options as in the Interfaces block. What `enable` produces, by role:

| Setting of `services.nebula.networks.homelab` | lighthouse                                           | every other member                                                        |
| --------------------------------------------- | ---------------------------------------------------- | ------------------------------------------------------------------------- |
| `ca`, `cert`, `key`                           | `cfg.caFile`, `cfg.certFile`, `cfg.keyFile`          | same                                                                      |
| `isLighthouse`, `isRelay`                     | `true`, `true`                                       | `false`, `false`                                                          |
| `lighthouses`, `relays`                       | `[ ]`                                                | `[ cfg.lighthouse.meshAddress ]` each                                     |
| `staticHostMap`                               | `{ }`                                                | `{ "<lighthouse.meshAddress>" = [ "<lighthouse.publicAddress>:4242" ]; }` |
| `listen.port`                                 | `4242`                                               | `4242`, or `0` when `roaming.enable`                                      |
| `firewall.outbound`                           | `[ { port = "any"; proto = "any"; host = "any"; } ]` | same                                                                      |
| `firewall.inbound`                            | `[ ]`                                                | `[ { port = "any"; proto = "any"; group = "admin"; } ]`                   |
| `settings.punchy`                             | unset                                                | `{ punch = true; respond = true; }`                                       |
| `settings.pki.blocklist`                      | `blocklist`                                          | `blocklist`                                                               |

`blocklist` is a `let` binding in the module, an empty list with a one-line comment: certificate fingerprints (SHA-256, hex) of revoked certificates.

`firewall.inbound` is one definition, a list built with `++ lib.optional` for the gateway rule Task 4 adds. Two separate definitions would merge in an order the module does not control.

Also in this step:

- When `config.theonecfg.services.sops.enable`: `sops.secrets."nebula/host-key"` with `owner = "nebula-homelab"` and `restartUnits = [ "nebula@homelab.service" ]`, and `theonecfg.services.nebula.keyFile = mkDefault config.sops.secrets."nebula/host-key".path`.

- `environment.systemPackages = [ config.services.nebula.networks.homelab.package ]`. The upstream module does not put `nebula` on the path, and the owner's checks use `nebula ctl`.

- Assertions:

  - `!(builtins.isPath cfg.certFile) || builtins.pathExists cfg.certFile`, with the message `theonecfg.services.nebula: no certificate at <path>. Sign one, see docs/runbooks/nebula-certificates.md.` Hosts take the default, which is a path. The VM test passes a string into a derivation's output, and checking that would build the derivation during evaluation.
  - At most one of `isLighthouse`, `gateway.enable`, `roaming.enable` is true.
  - Every `blocklist` entry matches `[0-9a-f]{64}`, with a message that names the bad entry. Nebula refuses to start on an entry that is not hex, and the unit then restarts without end (checked: `pki.blocklist entries are not hex certificate fingerprints`).

- [x] **Step 4: Run the test and see it pass**

Run: `git add -N nixosModules/services/nebula/module.nix && nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`
Expected: the build succeeds.

- [x] **Step 5: The missing-certificate message (Review Focus 3)**

Run: `nix eval --impure --expr '(builtins.getFlake (toString ./.)).nixosConfigurations.test-vm.extendModules { modules = [ { theonecfg.services.nebula = { enable = true; keyFile = "/x"; lighthouse.meshAddress = "10.10.0.1"; lighthouse.publicAddress = "192.0.2.1"; }; } ]; }' --apply 'c: c.config.system.build.toplevel.drvPath'`
Expected: fails, and the error text contains `no certificate at` and `docs/runbooks/nebula-certificates.md`.

- [x] **Step 6: Commit**

Two commits: the registry and module (`nixosModules.theonecfg.services.nebula: add a Nebula mesh member module`), then the test (`pkgs.theonecfgNixosTests.nebula-mesh: test mesh membership and lighthouse isolation`).

### Task 4: Gateway role and the LAN route (agent)

**Files:**

- Modify: `nixosModules/services/nebula/module.nix`
- Modify: `overlays/nixosTests/nebula-mesh/package.nix`

**Interfaces:**

- Consumes: Task 3's options.

- Produces: `gateway.enable`, `gateway.lanInterface` and the route half of `roaming.enable` take effect.

- [x] **Step 1: Extend the test**

Node changes:

- `gateway` gets `gateway.enable = true; gateway.lanInterface = "eth1"; lan.subnet = lanSubnet;`, and `socat` in `environment.systemPackages`.
- `roamer` gets `roaming.enable = true; lan = { subnet = lanSubnet; gatewayMeshAddress = mesh.gateway; dns = <gateway's VLAN 2 address>; };`.
- `lighthouse` gets `services.nebula.networks.homelab.settings.tun.unsafe_routes = [ { route = lanSubnet; via = mesh.gateway; } ];`, under a comment: what an intruder with root on the rented server would add. Without it the lighthouse has no route to the LAN range and the probes below would fail for that reason alone.

Change the start of `testScript`: take `roamer` out of the loop that waits for `nebula@homelab.service`, and put this after the loop, before the first ping:

```python
# A roaming member does not start Nebula at boot (owner, 2026-12-21).
roamer.wait_for_unit("multi-user.target")
roamer.fail("systemctl is-active nebula@homelab.service")
roamer.succeed("systemctl start nebula@homelab.service")
```

Append to `testScript`, with `gw_lan` and `lan_ip` interpolated from `nodes.gateway.networking.primaryIPAddress` and `nodes.lanhost.networking.primaryIPAddress`:

```python
# The gateway's LAN address and a LAN-only host, through the mesh.
assert roamer.succeed(f"curl -sf --max-time 8 http://{gw_lan}/").strip() == "gateway"
assert roamer.succeed(f"curl -sf --max-time 8 http://{lan_ip}/").strip() == "lanhost"
# The LAN-only host sees the gateway as the source.
lanhost.succeed(f"grep -q '^{gw_lan} ' /var/log/nginx/access.log")
roamer.succeed("ip route show 192.168.2.0/24 | grep -q 'dev nebula.homelab.*metric 2000'")
roamer.fail("ss -lun | grep -q ':4242 '")

# The lighthouse has a route into the tunnel for the LAN range, and the
# gateway's rules still refuse it (Review Focus 5).
lighthouse.succeed("ip route show 192.168.2.0/24 | grep -q 'dev nebula.homelab'")
lighthouse.fail(f"curl -sf --max-time 4 http://{gw_lan}/")
lighthouse.fail(f"curl -sf --max-time 4 http://{lan_ip}/")

# scheelite has private container networks and port forwards into them.
# The gateway forwards mesh to LAN and nothing else.
gateway.succeed(
    "ip netns add inner"
    " && ip link add ve-inner type veth peer name eth0 netns inner"
    " && ip addr add 10.233.1.1/32 dev ve-inner && ip link set ve-inner up"
    " && ip route add 10.233.1.2/32 dev ve-inner"
    " && ip -n inner link set lo up && ip -n inner link set eth0 up"
    " && ip -n inner addr add 10.233.1.2/32 dev eth0"
    " && ip -n inner route add 10.233.1.1/32 dev eth0"
    " && ip -n inner route add default via 10.233.1.1 dev eth0"
    " && iptables -w -t nat -A PREROUTING -p tcp --dport 5435"
    " -j DNAT --to-destination 10.233.1.2:5432"
    " && systemd-run --unit=inner-listener ip netns exec inner"
    " /run/current-system/sw/bin/socat TCP-LISTEN:5432,fork,reuseaddr EXEC:/run/current-system/sw/bin/true"
)
probe = "timeout 3 bash -c '</dev/tcp/{}/{}'"
gateway.wait_until_succeeds(probe.format("10.233.1.2", 5432), timeout=timedelta(seconds=30))  # control
lanhost.succeed(f"ip route add 10.233.1.0/24 via {gw_lan}")
lanhost.fail(probe.format("10.233.1.2", 5432))  # routed from the LAN
lanhost.fail(probe.format(gw_lan, 5435))  # port forward, from the LAN
roamer.fail(probe.format(gw_lan, 5435))  # port forward, from the mesh

# At home (Review Focus 4): a LAN route at NetworkManager's wifi metric wins.
roamer.succeed(
    "ip link add home0 type dummy && ip link set home0 up"
    " && ip addr add 192.168.2.200/24 dev home0 noprefixroute"
    " && ip route add 192.168.2.0/24 dev home0 metric 600"
)
roamer.succeed(f"ip route get {gw_lan} | grep -q 'dev home0'")
roamer.succeed("ip link del home0")

# Unattended reboot of the gateway (Review Focus 2).
gateway.shutdown()
gateway.start()
gateway.wait_for_unit("nebula@homelab.service")
roamer.wait_until_succeeds(
    f"curl -sf --max-time 8 http://{lan_ip}/", timeout=timedelta(seconds=120)
)
```

The `inner` namespace does not survive the gateway's reboot, so its block stays above the reboot block.

As built (2026-12-21): `socat` is called by its full path, because a unit started with `systemd-run` does not have the system profile on its path. The implementation went in two runs. With `networking.nat` and no forward policy the test failed at `lanhost.fail(probe.format("10.233.1.2", 5432))`: the LAN host got through. With the policy it passed.

- [x] **Step 2: Run it and see it fail**

Run: `nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`
Expected: fails at the first new `curl`, because nothing routes or admits LAN traffic yet.

- [x] **Step 3: Implement**

- `gateway.enable`: `{ port = "any"; proto = "any"; group = "admin"; local_cidr = cfg.lan.subnet; }` as the second entry of `firewall.inbound`, and `networking.nat = { enable = true; internalInterfaces = [ "nebula.homelab" ]; externalInterface = cfg.gateway.lanInterface; }`. No `ip_forward` sysctl: `networking.nat` sets it.

- `gateway.enable`, forwarding limited to mesh to LAN: `networking.firewall.extraCommands = "ip46tables -w -P FORWARD DROP";` and `networking.firewall.extraStopCommands = "ip46tables -w -P FORWARD ACCEPT";`. `networking.nat` turns forwarding on for every interface of the host. With the iptables firewall its own chain (`nixos-filter-forward`) holds only accept rules, for the internal interface toward the external one and for replies, and the chain's policy stays at accept (read in `nat-iptables.nix` at the pin). With the policy at drop, those accept rules are the whole list. scheelite has seven container networks and a port forward into each (TCP 5435 to 5441), all unreachable from outside today only because forwarding is off.

- `roaming.enable`: `settings.tun.unsafe_routes = [ { route = cfg.lan.subnet; via = cfg.lan.gatewayMeshAddress; metric = 2000; } ]`.

- `roaming.enable`, off at boot: `systemd.services."nebula@homelab".wantedBy = lib.mkForce [ ];`. The upstream module starts the unit with `multi-user.target`. The owner starts it on a laptop with `sudo systemctl start nebula@homelab` and stops it the same way. No option for this: every roaming member behaves so.

- [x] **Step 4: Run the test and see it pass**

Run: `nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`
Expected: the build succeeds.

- [x] **Step 5: Commit**

`nixosModules.theonecfg.services.nebula: add the LAN gateway role and the LAN route for roaming members`. The test changes go in the same commit.

### Task 5: DNS on a roaming member (agent)

**Files:**

- Modify: `nixosModules/services/nebula/module.nix`
- Modify: `overlays/nixosTests/nebula-mesh/package.nix`

**Interfaces:**

- Produces: the unit `nebula-lan-dns.service` on roaming members, and the resolvconf key `nebula.homelab`.

- [x] **Step 1: Extend the test**

Insert before the gateway reboot block:

```python
def nameservers():
    return roamer.succeed("grep '^nameserver' /etc/resolv.conf").split()[1::2]

# Stand-ins for what the local network registers: the entry NetworkManager
# makes on a real laptop, and one whose name sorts before "nebula" in every
# locale. openresolv lists entries it has no order for by name.
local_dns = {"192.168.1.250", "192.168.1.251"}
roamer.succeed("printf 'nameserver 192.168.1.250\\n' | resolvconf -a NetworkManager")
roamer.succeed("printf 'nameserver 192.168.1.251\\n' | resolvconf -a eth9.dhcp")
roamer.wait_for_unit("nebula-lan-dns.service")
ns = nameservers()
assert ns[0] == gw_lan and local_dns <= set(ns[1:]), ns

# The entry comes back after a restart of Nebula and after a crash.
for how in ("systemctl restart nebula@homelab.service",
            "systemctl kill -s KILL nebula@homelab.service"):
    roamer.succeed(how)
    roamer.wait_until_succeeds(
        f"systemctl is-active nebula-lan-dns.service"
        f" && grep -m1 '^nameserver' /etc/resolv.conf | grep -q '{gw_lan}'",
        timeout=timedelta(seconds=30),
    )
```

The assertions compare positions and membership, not the whole list, because the test VM may carry a resolver of its own. The second stand-in was added on 2026-12-21: with only the `NetworkManager` entry the test passed without `interface_order`, because `nebula.homelab` happened to sort first in the VM's locale. If the crash case fails, the unit's dependencies are wrong for an automatic restart and have to change (for example `partOf` in place of `bindsTo`); the assertion stays.

Append at the very end (it shuts nodes down):

```python
# Mesh unreachable (Review Focus 1): the local server stays behind AdGuard.
lighthouse.shutdown()
ns = nameservers()
assert ns[0] == gw_lan and local_dns <= set(ns[1:]), ns

# Nebula stopped: the LAN resolver is gone, the local server is still there.
roamer.systemctl("stop nebula@homelab.service")
roamer.wait_until_fails(f"grep -q '{gw_lan}' /etc/resolv.conf")
assert local_dns <= set(nameservers()), nameservers()
```

- [x] **Step 2: Run it and see it fail**

Run: `nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`
Expected: fails waiting for `nebula-lan-dns.service`.

- [x] **Step 3: Implement, under `roaming.enable`**

- `networking.resolvconf.extraConfig = "interface_order='lo lo[0-9]* nebula'";`

- `systemd.services.nebula-lan-dns`: `wantedBy`, `bindsTo` and `after` all `[ "nebula@homelab.service" ]`; `Type = "oneshot"`, `RemainAfterExit = true`; `path = [ config.networking.resolvconf.package ]`; start script `printf 'nameserver %s\n' <cfg.lan.dns> | resolvconf -a nebula.homelab`; `preStop` `resolvconf -d nebula.homelab`.

No metric and no `-x` on the `resolvconf -a` call. openresolv lists entries that carry a metric after all others, which was tested on 2026-12-20 and is recorded in the spec's "Away from home" section.

- [x] **Step 4: Run the test and see it pass**

Run: `nix build --no-link -L .#theonecfgNixosTests.nebula-mesh`
Expected: the build succeeds.

- [x] **Step 5: Commit**

`nixosModules.theonecfg.services.nebula: register the LAN resolver while Nebula runs on a roaming member`.

### Task 6: The droplet and magnetite's base system (owner, agent, owner)

**Files:**

- Create: `nixosConfigurations/magnetite/default.nix`
- Create: `nixosConfigurations/magnetite/disko.nix`
- Create: `docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md`
- Modify: `theonecfg/default.nix`
- Modify: `docs/reference/ores.md`

**Interfaces:**

- Produces: `theonecfg.knownHosts.magnetite = { type = "server"; forwardAgent = false; meshAddress = "10.10.0.1"; publicAddress = "<PUBLIC_IP>"; }` (the reserved address), which Task 3's lighthouse defaults read.

- Produces: the age recipient of magnetite, reported by the owner, for Task 7.

- [x] **Step 1 (owner): Create the droplet.** DigitalOcean console: Ubuntu LTS x64 image, Basic shared CPU, Regular, 1 GiB RAM / 25 GB disk (confirm the price and the transfer allowance on the pricing page first), region SFO3 (or SFO2), authentication by the YubiKey SSH key, hostname `magnetite`. No backups, no cloud firewall. Without a cloud firewall nothing at the provider blocks UDP 4242 (spec assumption 11). Then Networking → Reserved IPs: create a reserved IPv4 address in the same datacenter and assign it to the droplet (free while assigned). From here on `<PUBLIC_IP>` is that reserved address and `<DROPLET_IP>` is the address the droplet came with.

- [x] **Step 2 (owner): Resize for the install.** Power the droplet off, resize to the 2 GiB plan with the disk kept at 25 GB, power it on. The panel's option for that reads "Downscale anytime by keeping the storage size fixed (25 GB)" (seen 2026-12-21); the documentation calls it "CPU and RAM only". The installer needs 1.5 GB of RAM.

- [x] **Step 3 (owner): Read the droplet's network and disk, and make a password hash.**

```fish
ssh root@<DROPLET_IP> 'ip -4 -brief addr show eth0; ip route | grep default; free -m | head -2'
ssh root@<DROPLET_IP> 'ls -l /dev/disk/by-path/; lsblk -o NAME,SIZE,TYPE'
nix shell .#mkpasswd -c mkpasswd -m yescrypt
```

Report: the reserved address, the droplet's own address and prefix length, the anchor address (the `10.x` one on `eth0`), the default gateway, the `by-path` name of the 25 G disk, and the password hash for user `djacu` on magnetite. Use a password that is used nowhere else: it is typed for sudo on an internet-facing host at every deploy.

Check before going on: the anchor address is a `/16`. If it starts with `10.10.`, it contains the mesh range `10.10.0.0/24`. Stop, destroy the droplet and create it in the other region. This comes before the first signature, like Task 2.

Check the reserved address with UDP before going on. Nebula will be bound to the anchor address, and DigitalOcean's documentation does not say that a UDP reply sent from there leaves as the reserved address. In a root shell on the droplet (`ssh root@<DROPLET_IP>`):

```bash
python3 -c 'import socket; s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind(("<ANCHOR_IP>", 4242)); d, a = s.recvfrom(64); s.sendto(d, a)'
```

and from argentite, at home:

```fish
echo ping | nix shell .#socat -c socat -t3 - UDP:<PUBLIC_IP>:4242
```

Expected: `ping` comes back. pfSense only lets the reply in if it arrives from the reserved address, so this is the whole question. If nothing comes back, stop and report: the design's assumption 14 has failed and magnetite's network setup has to change before the install.

Result, 2026-12-21: droplet in SFO3, own address `143.198.102.150/20`, gateway `143.198.96.1`, anchor `10.48.0.5/16` (no collision with the mesh range), reserved address `164.90.247.144`, 25 G disk at `virtio-pci-0000:00:06.0`. The UDP echo through the reserved address came back.

- [x] **Step 4 (agent): Write the host.**

`nixosConfigurations/magnetite/disko.nix`: one disk at the reported `by-path` device, GPT, a 1 MiB `EF02` partition and an ext4 root on the rest. Same shape as the owner's `nixos-anywhere-test1` host (Socal-Nix-User-Group/socal-nug pull request 105).

`nixosConfigurations/magnetite/default.nix`:

```nix
{
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    ./disko.nix
  ];
  config = {
    system.stateVersion = "27.05";

    # DigitalOcean droplets boot with BIOS. disko sets the GRUB device.
    boot.loader.grub = {
      enable = true;
      efiSupport = false;
    };
    boot.kernelParams = [
      "net.ifnames=0"
      "console=tty1"
      "console=ttyS0,115200"
    ];

    # Droplets answer no DHCP. Addresses are copied from the droplet's netplan:
    # its own public address and its anchor address. The reserved address,
    # which everything else dials, is not configured on the droplet.
    networking.useDHCP = false;
    networking.interfaces.eth0.ipv4.addresses = [
      {
        address = "<DROPLET_IP>";
        prefixLength = <PREFIX>;
      }
      {
        address = "<ANCHOR_IP>";
        prefixLength = 16;
      }
    ];
    networking.defaultGateway = "<GATEWAY>";
    networking.nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];

    theonecfg.profiles.common.enable = true;
    services.pcscd.enable = false;
    services.openssh.settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "no";
    };

    users.mutableUsers = false;
    theonecfg.users.djacu.enable = true;
    users.users.djacu.hashedPassword = "<HASH>";

    # A 25 GB disk, and every deploy adds a system generation.
    nix.gc = {
      automatic = true;
      options = "--delete-older-than 30d";
    };
  };
}
```

The `nix.gc` block is the author's call. No other host in the repo sets it.

Registry: add the `magnetite` entry from the Interfaces block. `docs/reference/ores.md`: on the magnetite row set role `lighthouse`, hardware `DigitalOcean droplet (1 GiB)`, notes `Nebula lighthouse and relay`.

- [x] **Step 5 (agent): The runbook.** Fetch the owner's runbook and adapt it:

```bash
gh api 'repos/Socal-Nix-User-Group/socal-nug/contents/docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md?ref=2b9ec2a3e18c435b5caf5e82b293f8a37ba74266' --jq .content | base64 -d > docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md
```

Changes:

- The host is `magnetite`, and its disk is 25 G.

- References to the socal-nug design doc point at this plan's spec.

- The prerequisite "`nix flake check` is green" becomes the host build from Step 6.

- Add the resize steps (Steps 2 and 8 of this task) and the anchor check (Step 3).

- After the install the login is `djacu@<PUBLIC_IP>`, not root. The reboot check becomes `ssh -t djacu@<PUBLIC_IP> sudo reboot`.

- Add the host key comparison and the `ssh-to-age` step (Steps 7 and 9).

- Remove the ending that destroys the droplet, and the recovery by destroy and recreate. magnetite is long-lived.

- Add the reserved address: creating and assigning it (Step 1) and the UDP check (Step 3).

- Add a section "Rebuild magnetite" for a lost droplet. The reserved address stays in the account (at $5 a month while no droplet holds it) and moves to the new droplet, which must be in the same datacenter. Everything else about the new droplet is new: its own address, its anchor address, its gateway and its SSH host key. In order: create the droplet and assign the reserved address to it; Steps 2 and 3 of this task; put the new addresses in `nixosConfigurations/magnetite/default.nix` (agent); install (Steps 7 to 9); replace the `magnetite_host` recipient in `secrets/.sops.yaml` (agent); `sops updatekeys secrets/magnetite.yaml` (owner, YubiKey); deploy magnetite. No other host and no phone changes, because they all dial the reserved address, and no certificate carries an address of the droplet. This can be done away from home.

- State the way back in when SSH to magnetite fails: the droplet's recovery console in the DigitalOcean panel, logging in as `djacu` with the password from Step 3.

- [x] **Step 6 (agent): Build and check.**

Run: `nix build --no-link .#nixosConfigurations.magnetite.config.system.build.toplevel`
Expected: succeeds.

Run (Review Focus 5): `nix eval .#homeConfigurations.argentite-djacu.config.programs.ssh.settings --apply 's: s ? magnetite'`
Expected: `false`.

Commit: `nixosConfigurations.magnetite: add the DigitalOcean droplet host`, and the runbook as `docs/runbooks: install a DigitalOcean droplet with nixos-anywhere`.

- [x] **Step 7 (owner): Install.** Follow the runbook. The command:

```fish
nix run .#nixos-anywhere -- --no-disko-deps --flake .#magnetite --target-host root@<DROPLET_IP>
ssh-keygen -R <DROPLET_IP>
ssh djacu@<PUBLIC_IP> 'systemctl is-system-running; findmnt -no FSTYPE /; free -m | head -2'
```

The install goes to the droplet's own address, as in the owner's runbook. Every command after it uses the reserved address, which also shows that SSH works through it.

Expected: `running`, `ext4`, about 2 GB of RAM. The first `ssh` asks to accept a new host key. Before accepting, open the droplet's console in the DigitalOcean panel, log in as `djacu` and run `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`; the fingerprint must be the one `ssh` shows. Step 9 derives magnetite's sops recipient from this key.

Reboot once (`ssh -t djacu@<PUBLIC_IP> sudo reboot`; `-t` gives sudo a terminal to ask for the password) and repeat the last command.

- [x] **Step 8 (owner): Resize back.** Power off, resize to the 1 GiB plan, power on. `ssh djacu@<PUBLIC_IP> free -m` shows about 1 GB. The address is unchanged.

- [x] **Step 9 (owner): The age recipient.**

```fish
ssh djacu@<PUBLIC_IP> cat /etc/ssh/ssh_host_ed25519_key.pub | nix shell .#ssh-to-age -c ssh-to-age
```

Report the `age1...` line.

Result, 2026-12-21: installed twice. The first hash was that of an empty password (`mkpasswd` accepts an empty line): the Recovery Console let `djacu` in with no prompt, sudo refused the empty password, and nothing on the host could become root. The droplet was put back on Ubuntu with Settings → Rebuild, which kept its addresses, its size and the root SSH key, and installed again with a checked hash. The empty-password hash was replaced in the commit before any push. After the second install: host key fingerprint `SHA256:4sH4iPumIVwGOheo8qQdsT3GV/wjzrDKmwAg6u3LqYU`, compared on the Recovery Console; sudo takes the password; the reboot check passed; resized back to 1 GiB with both addresses unchanged; recipient `age1l4mt7uqcd56g3qa6zhsqdvf07dn6prw5yf7xkz58hs58jjsr2e6qv4ag2a`. The console that works is the Recovery Console (Settings tab). The Droplet Console needs DigitalOcean's agent. The runbook has the hash check and both console notes.

### Task 7: sops rules and the certificate runbook (agent)

**Files:**

- Modify: `secrets/.sops.yaml`

- Create: `docs/runbooks/nebula-certificates.md`

- [x] **Step 1:** In `secrets/.sops.yaml` add the anchor `&magnetite_host <recipient from Task 6>` and two creation rules: `path_regex: magnetite\.yaml$` with `pgp: [ *djacu_pgp ]` and `age: [ *magnetite_host ]`; and `path_regex: nebula-ca\.yaml$` with `pgp: [ *djacu_pgp ]` only, under a comment that says the CA key has no host recipient on purpose.

- [x] **Step 2:** Write `docs/runbooks/nebula-certificates.md` with these sections and command blocks. All commands are for the owner, in fish, run from the repo root. The sops and nebula-cert command forms below were checked on 2026-12-20 with a throwaway key and dummy content.

Setup, at the top of every session:

```fish
nix shell .#nebula .#sops .#jq
set w (mktemp -d -p /dev/shm nebula.XXXXXX)
```

`$w` is on tmpfs. It holds the CA key and new host keys in the clear while the session lasts, and any process of the owner's user can read it. Close agent sessions on the workstation before starting. If the shell exits before the cleanup line at the end, remove `/dev/shm/nebula.*` by hand.

Create the CA (once):

```fish
mkdir -p nixosModules/services/nebula/pki
nebula-cert ca -name theonecfg -duration 87600h -out-crt nixosModules/services/nebula/pki/ca.crt -out-key $w/ca.key
printf 'nebula:\n    ca-key: placeholder\n' > secrets/nebula-ca.yaml
sops --config secrets/.sops.yaml encrypt -i secrets/nebula-ca.yaml
grep -c 'recipient: age1' secrets/nebula-ca.yaml
jq -Rs . < $w/ca.key | sops set --value-stdin secrets/nebula-ca.yaml '["nebula"]["ca-key"]'
```

The `grep` must print `0`: the CA file has no host recipient. If it prints anything else, stop before the last line puts the key in. `nebula-cert ca` writes the key first and refuses to overwrite it, so a failed run needs `rm $w/ca.key` before the retry.

Load the CA key, in every later session before signing:

```fish
sops decrypt --extract '["nebula"]["ca-key"]' secrets/nebula-ca.yaml > $w/ca.key
```

Sign a NixOS host (name, mesh address and extra flags from the table):

```fish
nebula-cert sign -ca-crt nixosModules/services/nebula/pki/ca.crt -ca-key $w/ca.key \
  -name <host> -networks <mesh address>/24 -groups <group> <extra flags> \
  -out-crt nixosModules/services/nebula/pki/<host>.crt -out-key $w/<host>.key
```

| Host      | Mesh address | Group   | Extra flags                     |
| --------- | ------------ | ------- | ------------------------------- |
| magnetite | `10.10.0.1`  | `edge`  | none                            |
| scheelite | `10.10.0.2`  | `admin` | `-unsafe-networks 10.0.10.0/24` |
| argentite | `10.10.0.3`  | `admin` | none                            |
| ilmenite  | `10.10.0.6`  | `admin` | none                            |

Store the host key. If `secrets/<host>.yaml` does not exist yet:

```fish
printf 'nebula:\n    host-key: placeholder\n' > secrets/<host>.yaml
sops --config secrets/.sops.yaml encrypt -i secrets/<host>.yaml
```

Then, for every host:

```fish
jq -Rs . < $w/<host>.key | sops set --value-stdin secrets/<host>.yaml '["nebula"]["host-key"]'
```

Sign a phone (the private key never leaves the phone): load the CA key as above, save the public key shown by the Mobile Nebula app as `$w/phone.pub`, then

```fish
nebula-cert sign -ca-crt nixosModules/services/nebula/pki/ca.crt -ca-key $w/ca.key \
  -in-pub $w/phone.pub -name phone -networks 10.10.0.10/24 -groups admin \
  -out-crt nixosModules/services/nebula/pki/phone.crt
```

Check a certificate (no secret involved):

```fish
nebula-cert print -json -path nixosModules/services/nebula/pki/<name>.crt | jq '.[0].details'
```

End of every session: `rm -r $w`, then `git add nixosModules/services/nebula/pki secrets`.

Revoke a certificate:

```fish
nebula-cert print -json -path nixosModules/services/nebula/pki/<name>.crt | jq -r '.[0].fingerprint'
git rm nixosModules/services/nebula/pki/<name>.crt
```

Add the 64 hex characters to `blocklist` in `nixosModules/services/nebula/module.nix`, then deploy every host, scheelite and magnetite first. One entry blocks one certificate, not a name or a key.

Further sections of the runbook, each a short list of steps:

- "A lost or stolen device": First, from anywhere: power off the droplet in the DigitalOcean panel. Nothing is open at home, so that cuts every remote path for every device, the lost one included. Then, at home: revoke as above and deploy scheelite, argentite and ilmenite. Only then power the droplet on and deploy magnetite. For a NixOS device also remove its recipient and rule from `secrets/.sops.yaml` and delete its secrets file. The phone app has no blocklist setting, so a phone never refuses a revoked certificate itself; the hosts do.

- "Replace or renew a certificate": `nebula-cert sign` refuses to overwrite a certificate file. The old certificate stays in git history and stays valid until 2036, so revoke it as above before signing the new one.

- "A break-in at magnetite": Revoke its certificate, rebuild the droplet (the droplet runbook's "Rebuild magnetite"), and sign a new certificate for it.

- "Add a machine": Its mesh address comes from the address plan in the spec and cannot change without re-signing. In order: `meshAddress` in the registry; a recipient (`ssh-to-age` on the machine's host key) and a rule in `secrets/.sops.yaml`; sign and store the key; enable `theonecfg.services.sops` and `theonecfg.services.nebula` on the host, with `roaming.enable` on a laptop; deploy.

- "Expiry": Every certificate ends with the CA, in December 2036. Before then: create a second CA, put both CA certificates in `ca.crt` (Nebula loads every certificate in that file), deploy every host, sign every member again under the new CA, deploy, then remove the old CA certificate.

- "Without the YubiKey": The CA key is encrypted to the owner's PGP key only. It is recovered with the offline backup of that key (`docs/runbooks/renew-yubikey-gpg-subkeys.md`). The owner confirms once that the backup holds the encryption subkey.

- [x] **Step 3 (owner or agent, on argentite):** argentite's recipient in `secrets/.sops.yaml` has never decrypted anything. Check that it still matches the host key: `nix shell .#ssh-to-age -c ssh-to-age -i /etc/ssh/ssh_host_ed25519_key.pub` prints the `argentite_host` value. It did on 2026-12-20. If it differs, replace the anchor before Task 8.

- [x] **Step 4:** Commit: `secrets/.sops.yaml: add magnetite and a PGP-only rule for the Nebula CA key`, and `docs/runbooks: sign and revoke Nebula certificates`.

### Task 8: The CA and the first three certificates (owner)

Requires Task 2 and the anchor check in Task 6 Step 3 to have reported no collision.

- [x] **Step 1:** Follow `docs/runbooks/nebula-certificates.md`: create the CA, then sign magnetite, scheelite and argentite. `secrets/magnetite.yaml` and `secrets/argentite.yaml` are new files. `secrets/scheelite.yaml` exists and gets one new key.
- [x] **Step 2:** Check each certificate with the runbook's print command. Expected: magnetite has `groups ["edge"]`, `networks ["10.10.0.1/24"]`; scheelite has `groups ["admin"]`, `networks ["10.10.0.2/24"]`, `unsafeNetworks ["10.0.10.0/24"]`; argentite has `groups ["admin"]`, `networks ["10.10.0.3/24"]`; every `notAfter` is in 2036.
- [x] **Step 3:** `git add` the new files under `nixosModules/services/nebula/pki/` and `secrets/`, and commit: `secrets: Nebula CA key and host keys for magnetite, scheelite and argentite`, with the certificates in the same commit.

### Task 9: Enable Nebula on the three hosts (agent)

**Files:**

- Modify: `nixosConfigurations/magnetite/default.nix`
- Modify: `nixosConfigurations/scheelite/default.nix`
- Modify: `nixosConfigurations/argentite/default.nix`

**Interfaces:**

- Consumes: Task 3's options, Task 6's registry entry, Task 8's certificates and secrets files.

- [x] **Step 1:** magnetite: `theonecfg.services.sops.enable = true;`, `theonecfg.services.nebula = { enable = true; isLighthouse = true; };`, and `services.nebula.networks.homelab.listen.host = "<ANCHOR_IP>";` under a comment: traffic for the reserved address arrives at the anchor address, and a reply only leaves as the reserved address when it is sent from there. With the default (`0.0.0.0`) Nebula answers from the droplet's own address and no member gets a reply (run in simulation on 2026-12-21: every check failed with the default and passed with the anchor).

- [x] **Step 2:** scheelite: inside its existing `theonecfg.services = { ... }` block add `nebula.enable = true;`. The gateway role comes in Phase 2.

- [x] **Step 3:** argentite: `theonecfg.services.sops.enable = true;` and `theonecfg.services.nebula.enable = true;`.

- [x] **Step 4:** Build all three.

Run: `nix build --no-link .#nixosConfigurations.{magnetite,scheelite,argentite}.config.system.build.toplevel`
Expected: all succeed.

Run: `nix eval --raw '.#nixosConfigurations.argentite.config.sops.secrets."nebula/host-key".path'`
Expected: `/run/secrets/nebula/host-key`.

Run: `nix eval --json .#nixosConfigurations.scheelite.config.services.nebula.networks.homelab.staticHostMap`
Expected: `{"10.10.0.1":["<PUBLIC_IP>:4242"]}`.

Run: `nix eval --json .#nixosConfigurations.magnetite.config.services.nebula.networks.homelab.firewall.inbound`
Expected: `[]`.

Run: `nix eval --raw .#nixosConfigurations.magnetite.config.services.nebula.networks.homelab.listen.host`
Expected: `<ANCHOR_IP>`.

Run: `nix eval --json .#nixosConfigurations.scheelite.config.services.nebula.networks.homelab.settings.pki.blocklist`
Expected: `[]`. This is the path revocation takes into Nebula's configuration.

- [ ] **Step 5:** One commit per host, for example `nixosConfigurations.magnetite: run the Nebula lighthouse and relay`. Push the branch and open the PR.

### Task 10: Deploy and verify Phase 1 (owner, agent)

- [x] **Step 1:** Deploy in this order: magnetite, scheelite, argentite (commands in Global Constraints; magnetite's address is `<PUBLIC_IP>`).
- [x] **Step 2:** Verify.

```fish
ssh djacu@<PUBLIC_IP> 'systemctl is-active nebula@homelab; ss -lun | grep 4242'
ssh djacu@scheelite 'systemctl is-active nebula@homelab; journalctl -u nebula@homelab -b | grep certName=magnetite | tail -1'
ping -c2 10.10.0.2
timeout 3 bash -c "</dev/tcp/10.10.0.2/22"; echo ssh=$status
journalctl -u nebula@homelab -b | grep 'certName=magnetite' | tail -1
ssh djacu@<PUBLIC_IP> 'ping -c1 -W2 10.10.0.2 >/dev/null; echo ping=$status; timeout 3 bash -c "</dev/tcp/10.10.0.2/22" 2>/dev/null; echo ssh=$status; timeout 3 bash -c "</dev/tcp/10.10.0.2/443" 2>/dev/null; echo https=$status'
```

The remote login shell is fish on every host, so remote commands use `$status` too.

Expected: both units `active` and a listener on `<ANCHOR_IP>:4242`. scheelite and argentite each show a handshake line with `certName=magnetite`. From argentite the ping to scheelite's mesh address answers and the probe prints `ssh=0`. From magnetite: `ping=1`, `ssh=124`, `https=124`. 124 is `timeout` giving up on a packet that was dropped; a `0` there means magnetite reached scheelite and the phase has failed.

magnetite has no route to `10.0.10.0/24`, so a probe of a LAN address from there would fail for that reason and prove nothing. The VM test gives its lighthouse that route and checks that the gateway still refuses it.

Result of the first run, 2026-12-21: magnetite and scheelite passed, and argentite's handshakes with the lighthouse timed out. The home router keeps the source port of outgoing UDP (measured from argentite with three ports), so scheelite and argentite both arrived from port 4242 and the router dropped the second. Fix: the module's listen port became a default, and argentite sets 4243 on the upstream option. Steps 1 and 2 are repeated for argentite after that. Second run, same day: argentite pings scheelite's mesh address, the SSH probe prints `ssh=0`, and argentite's log has its handshake with magnetite.

- [x] **Step 3 (owner): magnetite comes back unattended.** `ssh -t djacu@<PUBLIC_IP> sudo reboot`, wait a minute, then `ssh djacu@<PUBLIC_IP> 'systemctl is-active nebula@homelab'` prints `active` and `ssh djacu@scheelite 'journalctl -u nebula@homelab --since -5min | grep certName=magnetite | tail -1'` shows a new handshake.

Result, 2026-12-21: rebooted at 22:10:53; Nebula was `active` afterwards and scheelite logged a new handshake with magnetite at 22:11:22.

- [x] **Step 4 (agent):** Record in the spec's "Remaining assumptions" that assumption 11 (the provider allows inbound UDP 4242 and a NixOS install) is confirmed, with the date.

- [ ] **Step 5:** Merge the PR.

Exposed after this phase: UDP 4242 and SSH on magnetite.

______________________________________________________________________

## Phase 2: ilmenite, routing, DNS, first remote access

### Task 11: Key-only SSH on every host (agent)

Decided by the owner on 2026-12-21: every machine stops accepting SSH passwords, malachite and cassiterite included, before a device leaves the house holding a certificate. Every `admin` member reaches the SSH port of every other member over the mesh, so a lost device could otherwise try passwords from anywhere.

**Files:**

- Modify: `nixosModules/profiles/common/module.nix`

- Modify: `nixosConfigurations/magnetite/default.nix`

- [x] **Step 1: Write the check and see it fail.**

Run: `nix eval --json .#nixosConfigurations --apply 'cs: builtins.mapAttrs (_: c: with c.config.services.openssh.settings; [ PasswordAuthentication KbdInteractiveAuthentication ]) cs'`
Expected now: `[true,true]` for every host but magnetite.

- [x] **Step 2: Implement.** New branch `djacu/remote-access-phase-2` from `main`. In `nixosModules/profiles/common/module.nix`, next to `services.openssh.enable`: `services.openssh.settings = { PasswordAuthentication = false; KbdInteractiveAuthentication = false; };`. Every host enables this profile (checked by `nix eval` on 2026-12-21), test-vm included. In `nixosConfigurations/magnetite/default.nix` remove the same two settings, which the profile now supplies, and keep `PermitRootLogin = "no"`.

- [x] **Step 3: Run the check.**

Run: the command from Step 1.
Expected: `[false,false]` for every host.

- [x] **Step 4:** Commit: `nixosModules.theonecfg.profiles.common: turn off SSH password authentication`.

The change reaches scheelite, argentite, ilmenite and magnetite with Task 15's deploy, which happens at home and before ilmenite's first trip. malachite and cassiterite get it when the owner next switches them on and deploys them; nothing in this plan waits for that. uraninite runs no SSH server.

After this, a lost YubiKey means no SSH into any host until Task 18's second key exists. The way in is then the machine's own console, and for magnetite the droplet's recovery console. (Task 18 found on 2026-12-22 that a second YubiKey with the same key already exists.)

### Task 12: ilmenite's recipient, certificate and key (owner, agent, owner)

**Files:**

- Modify: `secrets/.sops.yaml`

- Create: `secrets/ilmenite.yaml`, `nixosModules/services/nebula/pki/ilmenite.crt`

- [x] **Step 1 (owner):** On ilmenite: `nix shell .#ssh-to-age -c ssh-to-age -i /etc/ssh/ssh_host_ed25519_key.pub`. Report the `age1...` line.

- [x] **Step 2 (agent):** On the phase's branch: add `&ilmenite_host` and the rule for `ilmenite\.yaml$` (pgp and age) to `secrets/.sops.yaml`. Commit: `secrets/.sops.yaml: add ilmenite`.

- [x] **Step 3 (owner):** Runbook: sign ilmenite, create `secrets/ilmenite.yaml`, check the certificate (`groups ["admin"]`, `networks ["10.10.0.6/24"]`), commit certificate and secrets file together.

### Task 13: scheelite as gateway, ilmenite as roaming member (agent)

**Files:**

- Modify: `nixosConfigurations/scheelite/default.nix`

- Modify: `nixosConfigurations/ilmenite/default.nix`

- [x] **Step 1:** scheelite: `nebula = { enable = true; gateway.enable = true; gateway.lanInterface = "eno1"; };`.

- [x] **Step 2:** ilmenite: `theonecfg.services.sops.enable = true;` and `theonecfg.services.nebula = { enable = true; roaming.enable = true; };`.

- [x] **Step 3:** Build and check.

Run: `nix build --no-link .#nixosConfigurations.{scheelite,ilmenite}.config.system.build.toplevel`
Expected: both succeed.

Run: `nix eval --json .#nixosConfigurations.scheelite.config.services.nebula.networks.homelab.firewall.inbound`
Expected: two rules for group `admin`, the second with `"local_cidr":"10.0.10.0/24"`.

Run: `nix eval --json .#nixosConfigurations.ilmenite.config.services.nebula.networks.homelab.settings.tun.unsafe_routes`
Expected: `[{"metric":2000,"route":"10.0.10.0/24","via":"10.10.0.2"}]`.

Run: `nix eval .#nixosConfigurations.scheelite.config.networking.nat.externalInterface`
Expected: `"eno1"`.

Run: `nix eval --raw .#nixosConfigurations.scheelite.config.networking.firewall.extraCommands`
Expected: the output contains `-P FORWARD DROP`.

Run: `nix eval --json '.#nixosConfigurations.ilmenite.config.systemd.services."nebula@homelab".wantedBy'`
Expected: `[]`. The same path on scheelite gives `["multi-user.target"]`.

- [x] **Step 4:** One commit per host.

### Task 14: Machine names over SSH (agent)

**Files:**

- Modify: `theonecfg/default.nix` (`sshOverMesh = true` on argentite and ilmenite)

- Modify: `homeModules/users/djacu/programs/gpg/module.nix`

- [x] **Step 1: Write the checks and see them fail.**

Run: `nix eval --raw .#homeConfigurations.ilmenite-djacu.config.programs.ssh.settings.argentite.data.HostName`
Expected now: `argentite`. Expected after the change: `10.10.0.3`.

- [x] **Step 2: Implement.** In `mkHostMatchBlock`, `HostName` becomes the host's `meshAddress` when the registry entry has `sshOverMesh = true`, and stays the host name otherwise.
- [x] **Step 3: Run the checks.**

Run: `nix eval --raw .#homeConfigurations.ilmenite-djacu.config.programs.ssh.settings.argentite.data.HostName`
Expected: `10.10.0.3`.

Run: `nix eval --raw .#homeConfigurations.argentite-djacu.config.programs.ssh.settings.ilmenite.data.HostName`
Expected: `10.10.0.6`.

Run: `nix eval --raw .#homeConfigurations.ilmenite-djacu.config.programs.ssh.settings.scheelite.data.HostName`
Expected: `scheelite`.

Run: `nix eval .#homeConfigurations.ilmenite-djacu.config.programs.ssh.settings --apply 's: s ? magnetite'`
Expected: `false`.

- [x] **Step 4:** Commit: `homeModules.theonecfg.users.djacu.programs.gpg: reach argentite and ilmenite at their mesh addresses`. Push and open the PR.

As run, 2026-12-22: no PR. The owner checks each phase on the machines, fast-forwards `main` to the phase's branch and pushes (decided for Phase 1 on 2026-12-21). ilmenite's recipient was derived from the key the laptop presents on the LAN, after the owner compared its fingerprint on the laptop's own screen.

### Task 15: Deploy and verify Phase 2 (owner, agent)

- [x] **Step 1:** At home: deploy scheelite, argentite and magnetite, then ilmenite (locally on ilmenite), then apply the home configuration on argentite and ilmenite (commands in Global Constraints). This deploy also turns off SSH passwords (Task 11). For scheelite and magnetite, keep the session used for the deploy open until a second `ssh <host> true` has succeeded.
- [x] **Step 2: At home on wifi, on ilmenite.**

```fish
systemctl is-active nebula@homelab
sudo systemctl start nebula@homelab; sleep 3
ip route get 10.0.10.111
grep nameserver /etc/resolv.conf
resolvconf -l | head -20
ssh argentite true; and echo argentite-ok
for h in scheelite argentite; ssh -o PubkeyAuthentication=no -o PreferredAuthentications=keyboard-interactive,password $h true; end
timeout 3 bash -c "</dev/tcp/10.0.10.111/5435"; echo postgres-forward=$status
ssh djacu@<PUBLIC_IP> 'ping -c1 -W2 10.10.0.2 >/dev/null; echo ping=$status; timeout 3 bash -c "</dev/tcp/10.10.0.2/22" 2>/dev/null; echo ssh=$status'
```

Expected: the first line prints `inactive`, because a laptop does not start Nebula by itself. It also printed `inactive` right after the deploy that first brought the host key (2026-12-22). That case is special: `/run/secrets` did not exist yet. A later change of the host key does start Nebula on a laptop where it was stopped, because sops-nix asks for a restart of the units that use a changed secret and the switch starts a unit on that list (read in the pinned sources by the final review, not run). After the start, the route goes out the wifi interface, not `nebula.homelab`. Both password attempts end in `Permission denied` without asking for a password. The first `nameserver` is `10.0.10.111`. `resolvconf -l` shows the `nebula.homelab` entry before `NetworkManager`. `ssh argentite` now goes to `10.10.0.3` and asks to accept argentite's host key for that address; accepting it here, on the home network, means a later mismatch away from home is refused. `postgres-forward=124`: scheelite forwards for the mesh now, and the port forward into its Postgres containers is still closed to the LAN. From magnetite, `ping=1` and `ssh=124`, as in Task 10, now that scheelite carries the gateway rule.

Result, 2026-12-22, at home on wifi: all as expected. The route to `10.0.10.111` leaves by the wifi interface; `ssh argentite` reaches `10.10.0.3`, whose host key ilmenite already knew under argentite's LAN addresses; both password attempts are refused with only `publickey` offered; `postgres-forward=124`; from magnetite `ping=1` and `ssh=124`. The DNS unit takes about a second after Nebula starts, so `resolvconf -l` run in the same breath did not show the `nebula.homelab` entry yet. A moment later it was listed first. The command block now waits three seconds after the start.

- [x] **Step 3: Away from home, on ilmenite tethered to the phone.**

```fish
sudo systemctl start nebula@homelab; sleep 3
grep nameserver /etc/resolv.conf
curl -sI https://grafana.scheelite.dev | head -1
ssh scheelite true; and echo scheelite-ok
ssh argentite true; and echo argentite-ok
ping -c2 10.0.10.1
timeout 3 bash -c "</dev/tcp/10.0.10.111/5435"; echo postgres-forward=$status
for a in 10.10.0.2 10.10.0.3; sudo nebula ctl -socket /run/nebula/homelab/ctl.sock print-tunnel -json $a | tr -d ' \n' | grep -o '"currentRemote":"[^"]*"'; end
```

Expected: `10.0.10.111` is listed first, followed by the tether's server. Grafana answers with an HTTP status line. Both ssh lines print. pfSense's LAN address answers the ping, which proves the `local_cidr` rule and the source rewrite. `postgres-forward=124` from the mesh too.

The last line prints the address each tunnel currently sends to. For `10.10.0.2` (scheelite) an empty value means relayed through magnetite, and an address means direct. For `10.10.0.3` (argentite) the same reading applies. It must never be an address in `10.0.10.0/24`: that would be the tunnel to argentite running inside the tunnel to scheelite, which loses full-size packets on the real network (see the spec's "Machine names"). A roaming member's firewall prevents it since 2026-12-22.

Then in a browser on ilmenite: open two more services, one of them behind the Kanidm sign-in, and play a video in Jellyfin for a few minutes (requirement 2, assumption 4).

Result, 2026-12-22, on the phone's hotspot, typed over `ssh ilmenite` from argentite: `10.0.10.111` first and the hotspot's servers after it; Grafana answered `HTTP/2 302`; both ssh lines printed; `10.0.10.1` answered the ping; `postgres-forward=124`; `currentRemote` was empty for both tunnels, so both were relayed. The tunnel to argentite did not run inside the tunnel to scheelite as predicted. The browser checks are the owner's to report. `ssh argentite` from ilmenite left argentite without its own gpg-agent sockets, see the spec's "Machine names" and issue #94.

- [x] **Step 4: Away from home with Nebula stopped.**

```fish
sudo systemctl stop nebula@homelab
grep nameserver /etc/resolv.conf
curl -sI https://example.com | head -1
sudo systemctl start nebula@homelab
```

Expected: `10.0.10.111` is gone from the list, and example.com answers.

The last line leaves Nebula running. Stop it again if it should be off.

Result, 2026-12-22: with Nebula stopped the list held only the hotspot's servers and example.com answered `HTTP/2 200`. Browser checks on the hotspot: two more services, one behind the Kanidm sign-in, and Jellyfin playback all worked; both tunnels were still relayed afterwards. After Nebula was started again the tunnel between argentite and ilmenite formed inside the tunnel to scheelite and ssh from argentite stalled. That led to the firewall rule on roaming members and the second home member in the VM test.

After the rule was deployed to ilmenite (2026-12-22), from argentite with ilmenite on the hotspot: three of three full-size pings (`ping -s 1272`) answered and `ssh ilmenite` worked. argentite's log shows the laptop arriving through the relay there and from its LAN address at home, never from scheelite's address.

- [x] **Step 5 (agent):** From the owner's results, record in the spec's "Remaining assumptions" which of assumptions 1, 3, 4 and 5 are now confirmed, with the date. Commit on the phase's branch.
- [ ] **Step 6 (owner):** Merge the PR once Phase 3 is done. If the phone has to wait, merge now; Task 16's commit then goes on a new branch `djacu/remote-access-phase-3` with its own PR.

Requirements 1, 2 and 5 are met for the laptop. Requirement 4's path exists; Immich and Nextcloud themselves are not enabled.

______________________________________________________________________

## Phase 3: the phone

### Task 16: Enrol and verify the phone (owner, agent)

**Files:**

- Create: `nixosModules/services/nebula/pki/phone.crt`

- [x] **Step 1 (owner):** Install Mobile Nebula from the Play Store. Create a site; the app generates its key and shows the public key. Sign it with the runbook's phone section, and check the result with the runbook's print command: `groups ["admin"]`, `networks ["10.10.0.10/24"]`. Give the app the certificate and `ca.crt`.

- [x] **Step 2 (owner):** In the site's configuration: static host `10.10.0.1` → `<PUBLIC_IP>:4242`, lighthouse `10.10.0.1`, unsafe route `10.0.10.0/24` via `10.10.0.2`, and under Advanced → DNS resolvers `10.0.10.111`. Android's Private DNS setting: Off or Automatic. Leave the app's listen port at its default if that is 0 (a random port); it must not be 4242 or 4243, which scheelite and argentite use behind the same router. The app has no relay setting and needs none: a device uses the relay that the member it is reaching advertises, and scheelite advertises magnetite (checked in simulation with a member that lists no relay).

- [x] **Step 3 (owner): On cellular, wifi off.** Open `https://grafana.scheelite.dev` and the Jellyfin app. Both load. Note what the app's connection view shows for `10.10.0.2` (direct or relayed).

- [x] **Step 4 (owner): At home on wifi with the app on.** The same two still load. Note again what the connection view shows for `10.10.0.2`.

- [x] **Step 5 (agent):** Commit the phone's certificate: `nixosModules.theonecfg.services.nebula: record the phone's certificate`. Update assumptions 2, 9 and 10 in the spec with the results and the date.

If the DNS resolver setting does not work on the phone, stop. The spec says that question goes back to the owner.

Result, 2026-12-22: the phone's public key came over as a file, and the certificate and the CA went back as QR codes (`nebula-cert sign -out-qr`, `nebula-cert print -out-qr`). On cellular and at home on wifi with the site on, Grafana and the Jellyfin app loaded. The installed app's host page has no relay or remote section, so the path was read from scheelite's log: on cellular the phone arrived through the relay and moved to a direct connection 18 seconds later; at home it arrived from its own LAN address.

______________________________________________________________________

## Phase 4: hardening and monitoring

### Task 17: Certificate expiry metric and rule (agent, owner)

**Files:**

- Modify: `nixosModules/services/nebula/module.nix`

**Interfaces:**

- Produces: read-only option `theonecfg.services.nebula.certMetrics` (a package: a directory holding `nebula_certs.prom`).

- [x] **Step 1: Write the check and see it fail.**

Run: `nix build .#nixosConfigurations.scheelite.config.theonecfg.services.nebula.certMetrics && cat result/nebula_certs.prom`
Expected now: fails, the flake has no such attribute.

- [x] **Step 2: Implement.** New branch `djacu/remote-access-phase-4`. `certMetrics` is a `runCommand` over `./pki/*.crt` that writes one line per certificate, `nebula_cert_not_after_seconds{name="<details.name>"} <epoch seconds of details.notAfter>`, from `nebula-cert print -json`. When `config.theonecfg.services.monitoring.node-exporter.enable`: `services.prometheus.exporters.node.extraFlags = [ "--collector.textfile.directory=${cfg.certMetrics}" ]`. When `config.theonecfg.services.monitoring.prometheus.enable`: one entry in `services.prometheus.rules` with a single alert, `NebulaCertificateExpiring`, expression `nebula_cert_not_after_seconds - time() < 30 * 86400`.

- [x] **Step 3: Run the checks.**

Run: `nix build .#nixosConfigurations.scheelite.config.theonecfg.services.nebula.certMetrics && cat result/nebula_certs.prom`
Expected: one line per file in `pki/`, among them `nebula_cert_not_after_seconds{name="scheelite"} ` followed by a ten-digit number.

Run: `nix build --no-link .#nixosConfigurations.scheelite.config.system.build.toplevel`
Expected: succeeds.

- [x] **Step 4:** Commit: `nixosModules.theonecfg.services.nebula: export certificate expiry to Prometheus`. Push and open the Phase 4 PR.

- [x] **Step 5 (owner):** Deploy scheelite, at home (the module changed). Then:

```fish
ssh scheelite 'curl -s 127.0.0.1:9100/metrics | grep -c nebula_cert_not_after_seconds; curl -s 127.0.0.1:9090/api/v1/rules | grep -o NebulaCertificateExpiring'
```

Expected: the number of certificates in `pki/` plus two, then `NebulaCertificateExpiring`. The exporter adds a `# HELP` and a `# TYPE` line that also carry the metric's name. That shows the metric is scraped and the rule is loaded.

Result, 2026-12-22: `8` and `NebulaCertificateExpiring`. Six certificates (argentite, ilmenite, magnetite, phone, scheelite and the CA), the exporter reports no read error, Prometheus holds all six series, and the rule is loaded and inactive.

There is no Alertmanager and no SMTP relay (issue #53). The rule shows on the Alerts page of Prometheus's UI (`prometheus.scheelite.dev`) and notifies nobody. No Grafana panel is added: the repo provisions no dashboards, and the spec was changed to say so.

### Task 18: A second SSH key (owner, agent)

**Files:**

- Modify: `nixosModules/users/djacu/module.nix`

- [x] **Step 1 (owner):** Provide the public key line of a second key that does not live on the YubiKey in daily use. The key is as strong as the first: `djacu` is a trusted Nix user on every host, which is root in practice, and this key logs in to magnetite from the internet. Keep its private half offline or on a second hardware key.

- [x] **Step 2 (agent):** Append it to `users.users.djacu.openssh.authorizedKeys.keys`. Build scheelite and magnetite. Commit on the Phase 4 branch: `nixosModules.theonecfg.users.djacu: add a second authorized SSH key`. If the key arrives after the Phase 4 PR has merged, use a new branch and PR.

- [x] **Step 3 (owner):** Deploy to every host, verify a login with the second key on scheelite and magnetite, merge.

Result, 2026-12-22: no change needed. The owner has four YubiKeys. A second one, read on argentite with `gpg --card-status`, has another serial number and the same signature, encryption and authentication keys as the one in daily use. Every host already accepts it, because the authorized key in `nixosModules/users/djacu/module.nix` is that authentication key. The other two cards were not read.

### Task 19: Direct connections (owner, agent, optional, any time after Task 10)

- [x] **Step 1 (owner):** Do Step 2 first. On 2026-12-21 the router was found to keep UDP source ports already, so this rule is probably not needed. Only if Step 2 shows a relayed path on a network known to keep ports: pfSense: Firewall → NAT → Outbound, mode Hybrid. Add a rule at the top: interface WAN, source `10.0.10.111/32`, protocol UDP, source port `4242`, Static Port checked.
- [x] **Step 2 (owner):** From ilmenite on a network away from home, after a few megabytes of traffic to scheelite, run the `print-tunnel` line from Task 15 Step 3 for `10.10.0.2`.

Expected on a network whose router keeps port numbers: `currentRemote` holds the home's public address. An empty value means the path stays relayed on that network, which still works. The tunnel to argentite (`10.10.0.3`) is relayed or direct in the same way. It no longer runs inside the tunnel to scheelite (Task 15).

- [x] **Step 3 (agent):** Record the owner's decision and the result in the spec's open item 4, with the date.

Result, 2026-12-22: no rule added. The router already keeps UDP source ports. The phone on cellular moved to a direct tunnel 18 seconds after connecting. ilmenite behind the phone's hotspot stayed relayed, before and after a few minutes of video. The spec's open item 4 says so.

______________________________________________________________________

## Final review

Run on 2026-12-22 by a fresh reviewer over everything since `25736ff`. No critical finding. Fixed on `djacu/remote-access-review-fixes`:

- scheelite's Nebula let LAN-side packets to a member through only while it still tracked their connection. The gateway now has an outbound rule for the LAN range. Seen on scheelite before the fix: `ping -I 10.0.10.111 10.10.0.3` got no reply.
- The forward policy was set back to accept on every firewall reload and while the firewall was stopped. Nothing resets it now, and evaluation fails if the gateway or roaming role is used with the firewall off.
- The VM test gained: a member reached from the gateway's LAN address, a LAN host refused on its way to the mesh, the policy through reload, stop and reboot, and revocation with a control fingerprint.
- The runbooks: powering off the droplet does not end a direct tunnel that is already up; the order for replacing a certificate and for a break-in at magnetite; `sops updatekeys` needs `--config secrets/.sops.yaml`; a rebuilt droplet cannot read its secrets until its recipient is replaced.

Left as they are, by decision or for later: the roaming rule looks up the Nebula user when the firewall starts; magnetite has no automatic updates and its password hash is in the repo; nscd can be left stopped by rapid resolver changes; scheelite tells the lighthouse its container addresses; the first ssh to argentite or ilmenite rests on trust on first use; an unattended reboot of argentite with sops has not been run; the VM test resolves no name.

## After the last phase

- [x] Set the spec's status line to implemented, with the date, and move both documents to `docs/plans/completed/`. In the same commit, change the references to the spec in `docs/runbooks/nebula-certificates.md` and `docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md` to the new path. Commit: `docs/plans: scheelite remote access is implemented`.
