# Plan: scheelite remote access (Nebula mesh + VPS lighthouse)

**Status:** Implemented. Approved by the owner on 2026-12-20, deployed and checked on the real machines in four phases on 2026-12-21 and 2026-12-22, then reviewed. Appendix A (public access) is not built. Implementation plan: `scheelite-remote-access-implementation.md`
**Started:** 2026-09-19
**Reviewed:** 2026-09-20 (adversarial pass against nixpkgs nebula 1.10.3 / caddy 2.11.4)
**Resumed:** 2026-11-29 (the pin now has nebula 1.12.0 / caddy 2.11.9)
**Decided:** 2026-12-20 (mesh: Nebula; DNS: all through the mesh; public access deferred)
**Tested:** 2026-12-20 (private path on nebula 1.12.0 in network namespaces, see "Local test")
**Rewritten:** 2026-12-20 as one design. Superseded text is kept in Appendix B
**Revised:** 2026-12-20 after an adversarial review of this document and the plan, and 2026-12-21 with the owner's answers, see the review log. Open item 7 is the owner's to finish on pfSense
**Owner:** djacu
**Supersedes:** `scheelite-external-access-options.md` (options doc, postponed since 2026-04-26)
**Companion docs:**

- `scheelite-homelab-services.md` — Phase 7 "External access" is this plan
- `scheelite-lan-access.md` — the `*.scheelite.dev` + Porkbun DNS-01 setup this builds on

## Summary

The owner's own devices get access to every service on scheelite, and SSH
to machines on VLAN 10, from outside the house. They connect over a Nebula
mesh. A small rented server (the VPS) is the only machine with a public
address. It runs a Nebula lighthouse and relay and nothing else. scheelite
connects outward to it, so nothing is opened on pfSense and no public DNS
name points at the house.

Access for family and friends is not built now. Its design is kept in
Appendix A so it can be added without redoing the private part.

Terms used below:

- Mesh: the private network Nebula builds between member machines. Each
  member has a mesh address in `10.10.0.0/24`.
- Lighthouse: the member with a public address that tells the others where
  each member currently is.
- Relay: a member that passes encrypted traffic between two members that
  cannot reach each other directly. It cannot read that traffic.
- CA: the signing key that issues each member's certificate.

## Context

Every service on scheelite binds to `127.0.0.1` and is fronted by Caddy on
`<svc>.scheelite.dev:443`: 20 vhosts, 14 of them behind
`forward_auth_kanidm` (counted with `nix eval` on 2026-12-20). AdGuard
rewrites `*.scheelite.dev` to `10.0.10.111`, so the names work on the LAN
and nowhere else. No remote access to scheelite's services is set up today.
pfSense does have openings from before this work, found in the owner's
check on 2026-12-21: a VPN server and port forwards to other machines at
home, of uncertain use. They are not part of this design, see open item 7.

What already exists and is not part of this work:

1. TLS. Caddy issues Let's Encrypt certificates for `*.scheelite.dev` via
   Porkbun DNS-01 (custom Caddy build with the `caddy-dns/porkbun` plugin).
1. SSO. Kanidm and oauth2-proxy are live.
1. No public A records exist. `scheelite.dev` is NODATA publicly (parking
   records deleted 2026-09-06).

So the remaining work is reachability, not certificates and not identity.

## Requirements

Confirmed with the owner, in priority order:

1. Admin access to all service UIs from own devices, off-LAN.
1. Jellyfin streaming to own devices, off-LAN.
1. Family and friends streaming Jellyfin and requesting via Jellyseerr,
   from their own homes and devices. Soft since 2026-11-29: not needed now,
   to be kept possible. Nothing is built for it, and no choice made now
   should rule it out.
1. Mobile photo backup / file sync (Immich, Nextcloud; both
   `enable = false` on 2026-12-20).
1. SSH to machines on VLAN 10 from off-LAN.

Requirement 3 is the only one that needs a publicly reachable service. What
family would use, and whether anything may be installed on their devices,
is undecided and only matters when it becomes real. (The first draft said
relatives' Roku and Fire TV devices cannot run a VPN client. The owner
never named those devices, and the claim is only partly true.)

## Decisions

1. A rented VPS holds the only public address. The owner wants both
   benefits: an attack hits the rental and not the household uplink, and
   the home address never enters public DNS. The second cannot be undone
   later, because passive-DNS archives keep a published residential address
   permanently. Confirmed again on 2026-11-29 with only private access in
   scope. This design opens nothing on pfSense and points no public name
   at the house. What pfSense already has open is a separate matter, see
   open item 7.
1. Nebula for the mesh. Chosen by the owner on 2026-12-20, see "Approaches
   considered".
1. Private access only for now. Public access is deferred with requirement
   3 (Appendix A). Until then the VPS runs Nebula and nothing else, and its
   certificate group appears in no firewall rule.
1. One DNS answer everywhere, and AdGuard gives it. Away from home a device
   sends all its DNS to AdGuard through the mesh. Chosen by the owner on
   2026-12-20, see "Approaches considered". No split-horizon, no second
   name per host, no public record.
1. Gateway access to VLAN 10 through scheelite, with source-address
   rewriting on scheelite and no static route on pfSense. This matches the
   reasoning recorded in `nixosConfigurations/scheelite/default.nix` for
   keeping scheelite's networking independent of the router.

## Approaches considered

### The mesh

Ruled out before the comparison:

- Devices connecting straight to the house (a port forward on pfSense and
  a DNS name that follows the home address). Decision 1 excludes it.
- Tailscale's hosted service. The owner wants to self-host.
- Cloudflare Tunnel and Tailscale Funnel. Evidence in Appendix B.

Laid out side by side for the owner on 2026-12-20:

| Option                        | If the VPS is broken into              | Path of the traffic                | Adding a device               | Upkeep                              |
| ----------------------------- | -------------------------------------- | ---------------------------------- | ----------------------------- | ----------------------------------- |
| Nebula                        | No way into home                       | Direct when possible, else relayed | Sign a certificate            | Own CA and certificates             |
| WireGuard, VPS as hub         | Intruder is inside the private network | Always through the VPS             | Edit config, deploy the VPS   | Very little                         |
| WireGuard, VPS forwards       | No way into home                       | Always through the VPS             | Edit config, deploy scheelite | Little, one tunnel inside another   |
| Headscale                     | Intruder can add a device              | Direct when possible, else relayed | Log in once in the app        | Server, database, upgrades          |
| Login wall on the VPS, no VPN | Depends on where TLS ends              | Always through the VPS             | Nothing to install            | Every login page faces the internet |

The login wall does not cover SSH, and the Jellyfin apps cannot pass one
(jellyfin/jellyfin#16956 was closed as not planned on 2026-05-29).

The owner chose Nebula and did not state a reason.

One cell was tested the same day and is wrong as written. "Direct when
possible" holds only when neither router randomizes port numbers. With
pfSense's default the traffic stays relayed through the VPS, see "Local
test". Both WireGuard layouts always go through the VPS. Headscale meets
the same routers; the Tailscale client has more ways to get through them,
which were not tested.

The notes behind each row are in Appendix B: the Headscale comparison, the
two reasons WireGuard was first rejected and why they did not hold, and the
test of the WireGuard forwarder.

### DNS away from home

A name such as `grafana.scheelite.dev` resolves at home because pfSense's
DHCP hands out AdGuard as the DNS server. Away from home a device asks some
other server. Three ways to fix that were put to the owner:

1. Publish a wildcard record `*.scheelite.dev` with the LAN address in
   public DNS. No device configuration. Fails on networks that strip
   private addresses from DNS answers.
1. A rule on each device that sends only `scheelite.dev` queries to AdGuard
   (split DNS). On the laptops this needs systemd-resolved, which they do
   not run. The phone app has per-domain rules, but not on Android.
1. Send all DNS to AdGuard through the mesh while Nebula is running.

The owner chose 3 on 2026-12-20, after being told its costs: when the mesh,
the VPS or scheelite is down the device resolves nothing until Nebula is
switched off, sign-in pages on hotel and cafe networks may not load while
Nebula is on, and every lookup makes the trip home.

No public record is created. The analysis of option 1 is kept in Appendix
B only as a record of what was weighed.

## Architecture

```
   djacu's laptops + phone                  +------------+
      (mesh members)  --------------------> | magnetite  |  public IP
            |          lookup, relay        | lighthouse |  UDP 4242
            |                               |  + relay   |
            |                               +------------+
            | Nebula, encrypted end to end        ^
            | (through the relay, or direct       | scheelite connects
            |  when both routers allow it)        | outward
            v                                     |
   +--------------------------------------------------+
   |  scheelite 10.0.10.111 / mesh 10.10.0.2           |
   |  Caddy :443 -> vhosts -> services on 127.0.0.1    |
   |  AdGuard :53                                      |
   |  gateway to VLAN 10 (source rewrite)              |
   +--------------------------------------------------+
                          |
                    other VLAN 10 hosts
```

The VPS is a lighthouse and a relay. scheelite and every device keep a
connection open to it.

A connection between a device and scheelite always starts through the
relay. Nebula then probes the direct path and moves to it when both routers
let the probes through, which needs both routers to keep port numbers
stable. pfSense does not by default, so as things stand all remote traffic
is relayed through the VPS. It is encrypted between the device and
scheelite, and the VPS cannot read it. See "Local test" and open item 4.
Remote traffic to another home member takes a longer way, see "Machine
names".

## Address plan

| Thing           | LAN address                               | Mesh address                          |
| --------------- | ----------------------------------------- | ------------------------------------- |
| Nebula network  | —                                         | `10.10.0.0/24`                        |
| `magnetite`     | (reserved public address at the provider) | `10.10.0.1`                           |
| scheelite       | `10.0.10.111`                             | `10.10.0.2`                           |
| argentite       | DHCP, VLAN 10                             | `10.10.0.3`                           |
| cassiterite     | DHCP                                      | `10.10.0.4` (reserved, joins later)   |
| malachite       | DHCP                                      | `10.10.0.5` (reserved, joins later)   |
| ilmenite        | DHCP, VLAN 10                             | `10.10.0.6`                           |
| phone (Android) | VLAN 10 wifi at home                      | `10.10.0.10`, further phones above it |

Members now (owner, 2026-12-20): the VPS, scheelite, argentite, ilmenite and
one Android phone. cassiterite and malachite are not in everyday use and
can join later. Their addresses are reserved and they are in no phase
below.

`10.10.0.0/24` does not collide with VLAN 10 (`10.0.10.0/24`). Whether it
collides with any other home VLAN, or with the private address
DigitalOcean puts on the droplet, is unverified, see open item 3.

A host's mesh address is baked into its certificate at signing time
(`nebula-cert sign -networks 10.10.0.2/24`). It is not set in Nix config.
Any module option that mentions the address exists only so firewall and
route config can refer to it, and must agree with the certificate.

## Certificates (PKI)

Nebula uses its own CA. Three artifacts per host: the CA certificate
(public), the host certificate (public), the host private key (secret).

- CA lifetime: `nebula-cert ca -name theonecfg -duration 87600h` (10
  years). The `nebula-cert` default is one year and host certificates are
  issued to expire one second before the CA. That default is a known
  footgun (slackhq/nebula#712) and must not be taken.
- The CA private key is never stored where a host can decrypt it on its
  own. It is kept in sops encrypted to `*djacu_pgp` only, with no host age
  recipient, so only the owner's PGP key can sign new certificates. That
  key is on the YubiKey, and its offline backup is the one described in
  `docs/runbooks/renew-yubikey-gpg-subkeys.md`. If the YubiKey is lost, the
  CA key is recovered with that backup; whether the backup holds the
  encryption subkey is for the owner to confirm. Since 2026-12-22 that
  matters less: the owner has more than one YubiKey, and a second one was
  read and carries the same encryption key. The CA key needs its own
  `creation_rules` entry in `secrets/.sops.yaml`.
- Author's call: the owner signs on a workstation with the YubiKey plugged
  in. The CA key is decrypted to tmpfs for the duration of the signing and
  removed afterwards. While it is there, any process running as the owner
  can read it, so no agent session runs on the workstation during a
  signing. The stricter alternative, signing on the air-gapped live system
  (uraninite) and moving certificates by USB, is not planned.
- Private keys of NixOS hosts are generated on the workstation at signing
  time (`nebula-cert sign` writes the key) and go straight into that host's
  sops file. A phone generates its own key and only its public key is
  signed.
- Author's call: host certificates take the default lifetime, which ends
  one second before the CA's, so about ten years. A lost device is handled
  by the blocklist, not by expiry. Everything therefore expires together in
  December 2036. The certificate runbook says how to bring in a second CA
  before then.
- Groups are set at signing time and drive Nebula's firewall:
  - `admin`: scheelite, argentite, the laptops, the phones.
  - `edge`: the VPS only. No rule names it while public access is deferred.
    Author's call: it is kept so the later public door needs no re-signing.
- scheelite's certificate must be signed with
  `-unsafe-networks 10.0.10.0/24`, or Nebula refuses to forward traffic to
  the LAN. This is the single easiest thing to forget in this design.
- Flags checked against nebula 1.12.0 in the flake (2026-12-20):
  `nebula-cert sign` takes `-networks` for the mesh address and
  `-unsafe-networks` for the LAN range. `-ip` and `-subnets` are the old
  names and are marked deprecated. `-in-pub`, `-groups`, `-duration` and
  `-version` are unchanged. Certificates are format version 2 by default,
  the format introduced in nebula 1.10. The Mobile Nebula source builds
  against nebula 1.12.0 (its `go.mod` on 2026-12-20).
- Revocation is `pki.blocklist`, a list of certificate fingerprints
  (SHA-256, hex). Nebula has no CRL or OCSP, and upstream notes the
  blocklist is not distributed by lighthouses, so each host needs it. Here
  the blocklist is a Nix list and `nixos-rebuild` distributes it. Limits,
  all found in the 2026-12-20 review:
  - It reaches a host only when the owner deploys to it, and the home
    hosts are deployed at home. For a device lost on a trip the immediate
    step is to power off the droplet in the provider's panel. That ends
    relayed and new connections. It does not end a direct tunnel that is
    already up (final review, 2026-12-22), so Nebula is also stopped on
    scheelite and argentite as soon as one of them can be reached. The
    runbook has the order.
  - The phone app has no blocklist setting (a `TODO` in its source), so a
    phone never refuses a revoked certificate itself. The hosts do.
  - One entry blocks one certificate. A host that is signed again leaves
    its old certificate valid until 2036 and readable in git history, so
    the old one is blocked before the new one is signed.
  - Nebula refuses to start on an entry that is not a fingerprint, and the
    unit then restarts without end. The module checks the format at
    evaluation.
- Expiry monitoring: a Prometheus textfile-collector metric carrying each
  certificate's `NotAfter`. See Phase 4 for the state of alert delivery.

## Nebula firewall

Nebula has its own firewall, separate from the NixOS firewall. It decides
by the group in the sender's certificate. A packet for the host itself has
to pass both. A packet that scheelite forwards to another LAN host passes
Nebula's firewall only: the NixOS firewall here is iptables-based and does
not filter forwarded traffic (see "Routing to VLAN 10" for what limits
it).

Since nebula 1.10 an inbound rule matches only traffic addressed to the
host's own mesh address unless the rule carries `local_cidr`. Upstream:
"When set to false, each inbound rule must contain a `local_cidr` if the
intention is to allow traffic to unsafe route." Without it, a laptop's
request to `10.0.10.111`, the address AdGuard hands out for every name, is
dropped at scheelite. Confirmed on 1.12.0 in the local test.

On scheelite:

```nix
firewall.inbound = [
  # Personal devices: anything on scheelite itself (mesh address) ...
  { port = "any"; proto = "any"; group = "admin"; }
  # ... and anything on VLAN 10 through the unsafe route. Required for
  # 10.0.10.111 to be reachable at all, and for the gateway role.
  { port = "any"; proto = "any"; group = "admin"; local_cidr = "10.0.10.0/24"; }
];
firewall.outbound = [
  { port = "any"; proto = "any"; host = "any"; }
  # What the LAN side sends to a member. Added after the final review on
  # 2026-12-22, see below.
  { port = "any"; proto = "any"; host = "any"; local_cidr = "10.0.10.0/24"; }
];
```

The second outbound rule was missing at first. On a host whose certificate
covers other networks, a rule without `local_cidr` covers the mesh address
only, outbound too. Replies from `10.0.10.x` then passed only while Nebula
still tracked the connection they belonged to (12 minutes for an idle TCP
connection), so an ssh session left idle would stall when the server spoke
first. Measured on scheelite before the fix: a ping to a member from
`10.0.10.111` got no reply. With the rule, new connections from the LAN to
the mesh are stopped by the kernel's forward policy alone (see "Routing to
VLAN 10").

On argentite and the laptops: the first inbound rule and the outbound rule.
Author's call: `admin` members admit each other on any port, and the NixOS
firewall on each host still decides which ports are open.

What that opens, stated plainly. Every `admin` member, the phone included,
reaches SSH on scheelite, argentite and ilmenite, and through scheelite
every port on every VLAN 10 host, pfSense's own address included, with
scheelite's address as the source. On 2026-12-20 all three hosts accept
SSH passwords (`PasswordAuthentication` and `KbdInteractiveAuthentication`
are both true, by `nix eval`). A lost phone or laptop that still holds its
certificate could therefore try passwords against those three hosts from
anywhere. Decided by the owner on 2026-12-21: every machine stops accepting
SSH passwords, malachite and cassiterite included, before the first device
leaves the house with a certificate. One setting in the shared profile
(`nixosModules/profiles/common`) covers every host. See Phase 2.

On the VPS: `firewall.inbound = [ ]` and the outbound rule.

The NixOS module defaults both `firewall.inbound` and `firewall.outbound`
to `[ ]`, so the outbound rule is not optional.

### What a break-in at the VPS gives

- The intruder holds the VPS's own certificate. Its group is in no rule, so
  it reaches nothing on the mesh and nothing on the LAN. Tested, also with
  the route to the LAN that an intruder with root would add (2026-12-20
  review, in simulation; the VM test repeats it).
- No new certificates. The CA key is not on the VPS.
- No reading of relayed traffic. The relay passes packets that are
  encrypted between the two members. By design, not tested.
- The intruder can stop the lighthouse and the relay. Remote access is then
  down. At home the services are unaffected, with two exceptions that need
  the lighthouse: a new SSH connection to argentite or ilmenite by name
  (those names point at mesh addresses, see "Machine names"), and a phone
  that has the app switched on.
- The intruder sees which members connect, from which addresses, when and
  how much. That includes the home address. A member also reports the
  addresses of its own network interfaces to the lighthouse, so the
  intruder learns LAN addresses and the addresses of scheelite's container
  networks.
- The intruder can give members false addresses for each other. A member
  then sends connection attempts to an address the intruder chose. The
  attempt only completes with a machine that holds a certificate for the
  mesh address being reached, which the intruder does not have.
- The intruder can capture the sudo password typed on the VPS at each
  deploy. That password is used nowhere else.
- The intruder can hand out wrong addresses for members. A connection to a
  wrong address fails, because the other end must present a certificate
  from the CA. By design, not tested.

## DNS

AdGuard on scheelite stays the single source of truth. It answers every
`*.scheelite.dev` name with `10.0.10.111`. No public DNS record is created
for any `scheelite.dev` name.

### At home

Unchanged. pfSense's DHCP hands out `10.0.10.111`. On argentite the
resolver list on 2026-12-20 is `10.0.10.111`, then `9.9.9.9` and `1.1.1.1`.

### Away from home

This repo configures DNS on exactly one host, scheelite. The laptops run
NetworkManager with openresolv (`rc-manager=resolvconf`, no
systemd-resolved; checked on argentite and by `nix eval` for ilmenite on
2026-12-20), and take whatever DNS servers the local network hands out.

Laptops: a unit tied to the Nebula service registers AdGuard for the mesh
interface when Nebula starts and removes it when Nebula stops. Sketch, not
tested:

```nix
systemd.services.nebula-lan-dns = {
  wantedBy = [ "nebula@homelab.service" ];
  bindsTo = [ "nebula@homelab.service" ];
  after = [ "nebula@homelab.service" ];
  # A unit's PATH does not include resolvconf.
  path = [ config.networking.resolvconf.package ];
  serviceConfig = {
    Type = "oneshot";
    RemainAfterExit = true;
  };
  script = "printf 'nameserver 10.0.10.111\\n' | resolvconf -a nebula.homelab";
  preStop = "resolvconf -d nebula.homelab";
};

# Entries whose key starts with "nebula" are listed first.
networking.resolvconf.extraConfig = "interface_order='lo lo[0-9]* nebula'";
```

The ordering was tested on 2026-12-20 with openresolv 3.17.4 and argentite's
`resolvconf.conf`, in a mount namespace with a stand-in NetworkManager
entry. With `interface_order` extended as above the mesh entry comes first.
Without it the order depends on the locale's sorting of the key names. With
an explicit metric (`-m 0`, as an earlier draft had it) the mesh entry comes
last, because openresolv lists entries that carry a metric after all the
others. `-x` leaves only the mesh entry, and `resolvconf -d` restores the
previous list in every case.

There are two variants, one flag apart:

- Listed first. AdGuard is the first server and the local network's servers
  stay behind it. When AdGuard does not answer, a lookup falls through to
  them after the resolver's timeout (5 seconds by default). That wait
  applies to every lookup in every program, since nothing remembers that
  the first server is down. The internet gets slow, not dead, and sign-in
  pages still load. The remedy is to stop Nebula. A lookup that falls
  through goes to the local network's server.
- Exclusive (`resolvconf -x`). AdGuard is the only server while Nebula
  runs. Nothing resolves when it is unreachable, until Nebula is stopped.

Author's call: listed first. It is how argentite resolves at home today,
and it keeps a laptop usable when the mesh is down. The owner chose "all
DNS through the mesh"; if that was meant strictly, use exclusive.

The 5 second wait stays at the resolver's default (owner, 2026-12-21). It
can only occur while Nebula is running and home cannot be reached. With
Nebula stopped the entry is gone and the laptop resolves as it does today.

Still to check on a laptop: the same order with the real NetworkManager
entry (`resolvconf -l`, `/etc/resolv.conf`).

Phone: the Mobile Nebula app's own DNS resolver setting, `10.0.10.111`,
under Site Details → Configuration → Advanced → DNS resolvers. On Android
the app hands the configured resolvers to the system VPN interface
(`builder.addDnsServer` in `NebulaVpnService.kt`), and they serve every
domain. The app also has a "match domains" setting for per-domain rules,
which its Android code logs as unsupported. Read in the app's source at
release v0.12.0 on 2026-12-20, not run on a phone. So on the phone all
queries go to AdGuard while the tunnel is up, with no fallback, which is
the behaviour the owner chose.

argentite: no DNS change. It stays at home.

The VPS does not use AdGuard. It has no reason to resolve `scheelite.dev`.

### Machine names

Only `scheelite` resolves by bare name today. AdGuard serves scheelite's
`/etc/hosts`, which maps `scheelite` to `10.0.10.111`. On argentite on
2026-12-20, `argentite` resolved to its own link-local address and
`ilmenite` did not resolve. The other machines take their LAN addresses
from DHCP.

With all DNS going to AdGuard, `ssh scheelite` works off-LAN as it does at
home. For the other members, author's call: reach them at their mesh
addresses, which are fixed by their certificates. Record each member's mesh
address in the host registry (`knownHosts` in `theonecfg/default.nix`) and
let the existing ssh host blocks
(`homeModules/users/djacu/programs/gpg/module.nix`, which set
`HostName = host` today) use it as `HostName`. `ssh argentite` then works
wherever Nebula is up on both ends. No AdGuard change.

Three consequences, found in the 2026-12-20 review, and a fourth found
on 2026-12-22 when the names first worked:

- At home these names now depend on the lighthouse. Two members learn each
  other's current addresses from it, so a new `ssh argentite` from ilmenite
  is expected to fail while the VPS is down, although both sit on the same
  LAN (read in Nebula's source, not run). The LAN address still works.
- Away from home, the laptop's connection to argentite could form inside
  the tunnel to scheelite. The lighthouse hands out argentite's LAN
  address, the laptop has a route to that range through scheelite, and
  Nebula sends a handshake to every address it knows and takes the first
  answer. In simulation that inner tunnel worked, with packets split in
  two on the way. On the real network it did not (2026-12-22): pings from
  argentite to ilmenite passed up to 1200 bytes of payload and failed at
  1272, and ssh stalled in its key exchange. Which path formed was a race,
  so the same pair had worked through the relay an hour earlier. A roaming
  member's firewall now drops packets that the Nebula user sends out of
  the Nebula interface, so that tunnel can only go through the relay or
  directly. At home Nebula's packets leave by the local interface and the
  rule does not see them.
- These host blocks forward the gpg and ssh agents. With Nebula stopped on
  a foreign network, `10.10.0.3` is whatever machine has that address
  there. ssh's host key check is what stops that, and it only can once the
  real key is on record. So the first `ssh argentite` and `ssh ilmenite`
  are made at home.
- The same host blocks put the origin's gpg-agent sockets in place of the
  target's own. When the session ends the target has none until
  `systemctl --user restart 'gpg-agent*.socket'` is run there. This is
  older than the mesh and showed up now because argentite and ilmenite
  are each used with their own key. The owner chose to fix the forwarding
  itself, tracked in issue #94. Until then the restart is the workaround.

### The answer must be reachable

AdGuard answers with `10.0.10.111`, and AdGuard itself is at
`10.0.10.111`. Roaming members carry a route for `10.0.10.0/24` via
scheelite, so both are reachable from anywhere:

```yaml
tun:
  unsafe_routes:
    - route: 10.0.10.0/24
      via: 10.10.0.2
      metric: 2000
      # install defaults to true (verified in upstream example config)
```

The metric exists so that when a laptop is at home on VLAN 10, the LAN's
own route wins and traffic does not go into the tunnel. It has to be higher
than the metric NetworkManager gives the LAN route (600 on wifi, observed
on argentite; 100 on ethernet, its documented default), because the lower
metric wins. Nebula installs the route with the metric given, and the
kernel prefers a second route at 600 or 100 (local test).

scheelite's Nebula firewall must admit the traffic: the `local_cidr` rule
above. The route alone is not enough.

## Routing to VLAN 10

scheelite acts as gateway for the rest of VLAN 10. The Nebula tun device is
`nebula.homelab` (`services.nebula.networks.<name>.tun.device` defaults to
`nebula.${name}`; at 14 characters it is inside the module's 15-character
assertion):

```nix
networking.nat = {
  enable = true;
  internalInterfaces = [ "nebula.homelab" ];
  externalInterface = "eno1";
};
```

`networking.nat` already sets `net.ipv4.conf.all.forwarding = true`
(verified in nixpkgs `nat.nix`), so no separate `ip_forward` sysctl is
needed. scheelite has no existing `networking.nat` configuration
(`networking.nat.enable` is false on 2026-12-20).

That sysctl turns forwarding on for every interface of scheelite, not only
from the mesh to the LAN, and scheelite forwards nothing today (no
forwarding sysctl is set, by `nix eval`). It has seven Postgres containers
on private networks (`10.233.N.0/24`), each with a port forward from
scheelite's TCP 5435 to 5441. Their `pg_hba` trusts the container network
without a password, and the module's comment gives the reason: nothing
routes there. With forwarding on, LAN hosts and mesh members could open
those ports, and only the source-address check in `pg_hba` would stand
between a VLAN 10 machine and the databases. Found in the 2026-12-20
review; the mechanism was reproduced in a namespace.

So the gateway role also limits forwarding. Author's call:

```nix
networking.firewall.extraCommands = "ip46tables -w -P FORWARD DROP";
```

An earlier version set the policy back to accept in the firewall's stop
commands. Those also run on every reload, so forwarding opened for a
moment each time, and stayed open while the firewall was stopped (final
review, 2026-12-22). Nothing resets the policy now: stopped, the gateway
forwards nothing, and a host that gives up the role keeps the policy until
it reboots.

With the iptables firewall, `networking.nat` adds accept rules for traffic
from the internal interface to the external one and for replies, and
leaves everything else to the chain's policy, which is accept (read in
`nat-iptables.nix` at the pin). With the policy at drop, mesh to LAN and
its replies are all that scheelite forwards. Not run yet. The VM test
checks both directions: a mesh member still reaches a LAN host, and
neither a LAN host nor a mesh member reaches a private network or a port
forward behind the gateway.

The masquerade rewrites the source of traffic arriving from the mesh and
leaving toward the LAN, so replies return to scheelite and are not dropped
by hosts that have never heard of `10.10.0.0/24`. The local test showed a
LAN-only host seeing such a request as coming from `10.0.10.111`.

State of scheelite's NixOS firewall on 2026-12-20 (`nix eval`): TCP 22, 53,
80, 443 and UDP 53 are open on all interfaces, the reverse-path check is
`loose`, and the firewall is iptables-based. So mesh traffic to Caddy,
AdGuard and SSH on scheelite needs no new NixOS firewall rule. Forwarded
traffic from the mesh to other LAN hosts is not filtered by the NixOS
firewall at all (the iptables firewall filters only what is addressed to
the host). Nebula's `local_cidr` rule and the forward policy above are
what limit it. The VM test in Phase 1 covers this.

Alternative rejected: a static route on pfSense (`10.10.0.0/24` via
`10.0.10.111`). It preserves real source addresses, but places part of this
design outside the repo, contrary to decision 5.

Cost accepted: other VLAN 10 hosts see remote traffic as originating from
scheelite.

Only VLAN 10 is in scope. Other VLANs need pfSense rules.

## Nebula settings per role

Everything not covered by the module's typed options goes in `settings`
(freeform YAML, merged over the generated config; verified in the nixpkgs
module). The module's options at the pin (2026-12-20): `ca`, `cert`, `key`,
`enable`, `enableReload`, `firewall`, `isLighthouse`, `isRelay`,
`lighthouse`, `lighthouses`, `listen`, `relays`, `settings`,
`staticHostMap`, `tun`, `user`, `group`, `package`.

| Setting                           | `magnetite` | scheelite                     | argentite         | laptops / phones                             |
| --------------------------------- | ----------- | ----------------------------- | ----------------- | -------------------------------------------- |
| `isLighthouse`                    | true        | false                         | false             | false                                        |
| `isRelay` (→ `relay.am_relay`)    | true        | false                         | false             | false                                        |
| `lighthouses`, `relays`           | —           | `[ "10.10.0.1" ]`             | `[ "10.10.0.1" ]` | `[ "10.10.0.1" ]`                            |
| `staticHostMap`                   | —           | `10.10.0.1` → `<vps-ip>:4242` | same              | same                                         |
| `listen.port`                     | 4242        | 4242                          | 4243              | 0 (roaming: "recommended for roaming nodes") |
| `punchy.punch` / `punchy.respond` | —           | true / true                   | true / true       | true / true                                  |
| `tun.unsafe_routes`               | none        | none                          | none              | `10.0.10.0/24 via 10.10.0.2, metric 2000`    |

- Relays need both ends. `isRelay = true` on the VPS is not sufficient.
  The member being reached must list the VPS in `relays`: a device uses
  the relays its target advertises, not its own list. So scheelite and
  argentite must list it, or a failed direct connection to them means no
  connection. The module hardcodes `relay.use_relays = true`, so listing
  it is all that is needed. The table's "laptops / phones" column holds
  for the laptops. The phone app has no setting for `relays` or `punchy`
  and runs with Nebula's defaults. That is enough for a phone that starts
  the connection: in simulation a member with no `relays` entry reached
  scheelite through the VPS (2026-12-20 review).
- The module warns when a lighthouse or relay uses `listen.port = 0`. It
  is a warning and not an assertion; the module's only assertion is the
  tun device name length. It opens the listen port in the NixOS firewall
  (`networking.firewall.allowedUDPPorts`), so UDP 4242 on the VPS needs no
  manual firewall entry.
- The module sets `RuntimeDirectory = "nebula/${netName}"` and puts nebula
  1.12's control sockets under `/var/run/nebula/${netName}/` (read in the
  pinned module on 2026-12-20).
- `punchy` defaults to false for both. Upstream frames it as for "difficult
  NAT". It is enabled on every member behind a router, and costs a periodic
  empty packet.
- The VPS gets no `unsafe_routes`. It must have no path to VLAN 10.
- The VPS sets `listen.host` to its anchor address, because members reach
  it through a reserved address. See "The VPS".
- The module does not create the tun device itself. nebula 1.12 refuses a
  device that already exists (checked 2026-11-29).

## The VPS

A new NixOS host in this repo, named magnetite (the owner's choice,
2026-12-20). "The VPS" below means this host. It needs its role filled in
on the magnetite row of `docs/reference/ores.md`, and a `knownHosts` entry
with a `type` and `forwardAgent = false`: the owner's gpg and ssh agents
must not be forwarded to the internet-facing host. It has no DNS name and
is reached by its public address.

- What runs on it: Nebula as lighthouse and relay, and SSH. No Caddy, no
  Porkbun credentials, no AdGuard.
- What faces the internet: UDP 4242 and SSH. Nebula answers only peers
  presenting a certificate from the CA and drops everything else.
- Author's call: SSH stays reachable on the public address, with keys only
  (`PasswordAuthentication = false` from the first boot). The owner deploys
  to it with `nixos-rebuild --target-host`. Restricting SSH to the mesh
  would lock the owner out whenever Nebula on the VPS is broken.
- Provider requirements: a public IPv4 address, inbound UDP, x86_64 (every
  host in this flake uses `self.legacyPackages.x86_64-linux`), and a way to
  install NixOS. Size is irrelevant for a lighthouse. The monthly transfer
  allowance matters, because relayed traffic passes through the VPS and
  that includes Jellyfin video.

### Provider: DigitalOcean (confirmed by the owner, 2026-12-20)

The owner's first thought, recommended here, and confirmed by the owner on
2026-12-20. The recommendation rested on one reason above the others: the
owner has already installed NixOS on a DigitalOcean droplet
with nixos-anywhere and written the procedure down
(Socal-Nix-User-Group/socal-nug pull request 105, runbook
`docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md`, first
run 2026-11-16). What that runbook established and this host inherits:

- Droplets boot with BIOS, not EFI: GRUB on a GPT disk with a 1 MB EF02
  partition.
- Droplets get no DHCP answer. Every address is static, copied from the
  droplet's cloud-init netplan. With the NixOS default
  `networking.useDHCP = true` the host installs and comes up unreachable.
- No `/dev/disk/by-id`. The disk is addressed by path
  (`/dev/disk/by-path/virtio-pci-0000:00:06.0` on that droplet). `/dev/vdb`
  is the cloud-init volume, not a disk.
- `net.ifnames=0`, so the interface is `eth0` as in the netplan.
- The kexec installer needs at least 1.5 GB of RAM.
- The install needs `--no-disko-deps` (a `udevadm` version mismatch between
  the flake's systemd and the installer's).
- The installed system generates a new SSH host key. `ssh-to-age` runs
  after the install, which is the order Phase 1 uses.

That test host skipped sops-nix and impermanence. This host needs sops for
its Nebula key. Author's call: no impermanence on the VPS, and a plain ext4
root as in the runbook. The host keeps one piece of state, its SSH host
key, which is also the identity sops encrypts its secrets to. Its
certificate is in the repo and its Nebula key is in sops. A rebuilt
droplet therefore needs a new sops recipient; the droplet runbook gets a
"Rebuild magnetite" section for that.

The droplet has a second, private address on the same interface (the
"anchor", a `10.x.y.z/16`). It must not fall in `10.10.0.0/16`, or it
would contain the mesh range. Checked when the droplet is created, before
anything is signed.

Size and cost. From DigitalOcean's documentation (read 2026-12-20): inbound
transfer is free, outbound counts against the allowance, overage is $0.01
per GiB, and a CPU-and-RAM-only resize can be reversed later because the
disk does not grow. Plan figures are from secondary sources and need
confirming on DigitalOcean's pricing page before buying: $6 a month for
1 GiB of RAM with 1000 GiB of transfer, $12 for 2 GiB with 2000 GiB, $4
for 512 MiB with 500 GiB. Proposed: create the 1 GiB droplet, resize it to
2 GiB (CPU and RAM only) for the install, and resize it back afterwards.
The resize round trip was done on 2026-12-21: up to 2 GiB with the disk kept at
25 GB, back down to 1 GiB after the install, and the droplet's addresses
did not change. A relayed video stream at 8
Mbit/s is about 3.6 GB an hour, so 1000 GiB covers close to 300 hours a
month.

Region: the one nearest home, because every relayed packet goes from home
to the VPS and on to the device. DigitalOcean's US west coast regions are
SFO2 and SFO3.

The VPS's public address is in every member's configuration, and typed by
hand into the phone. A destroyed and recreated droplet gets a new address
of its own. Chosen by the owner on 2026-12-21: a reserved address
(DigitalOcean's "Reserved IP"), which belongs to the account and not to
the droplet. Members dial the reserved address, so a rebuilt droplet needs
no change on any other machine and can be brought back from anywhere.
From DigitalOcean's documentation (read 2026-12-21): free while assigned
to a droplet, $5 a month while unassigned, and it moves only between
droplets in the same datacenter. The documentation does not say what
happens to it when its droplet is destroyed.

What it changes on the VPS. Traffic for the reserved address arrives at
the droplet's anchor address, and the droplet's own public address keeps
working beside it. By default a program answers from the droplet's own
address. A member that sent to the reserved address would then get its
answer from a different one, and its router would drop it. So Nebula on
the VPS is bound to the anchor address (`listen.host`). In the namespace
test, with a stand-in for the reserved address, every check failed with
Nebula listening on all addresses and all sixteen passed with it bound to
the anchor (2026-12-21). Whether DigitalOcean's network sends such a
reply out as the reserved address is not in its documentation; a UDP echo
through the reserved address is checked when the droplet is created,
before anything depends on it (assumption 14).

Not compared in depth: Hetzner's US locations (secondary sources disagree
on its 2026 prices and put the entry plan near $20 a month with 1 TB),
Vultr and Linode. None has an install procedure the owner has already run.

## Module design

New `nixosModules/services/nebula/module.nix`, wrapping
`services.nebula.networks.<name>`, following the standard skeleton
(`mkEnableOption` from `lib.options`, `mkIf`/`mkMerge` from `lib.modules`).
Every `module.nix` under `nixosModules/` is imported automatically.

Sketch of the options. Names are the builder's to settle, and the
implementation plan's Task 3 settles them. Keep the set as small as the
hosts need:

```
theonecfg.services.nebula = {
  enable       = true;
  network      = "homelab";      # systemd unit is nebula@homelab
  # Informational: must equal the -networks address in this host's cert.
  # Used only to build firewall and route config.
  address      = "10.10.0.2";
  isLighthouse = false;          # true only on magnetite
  isRelay      = false;          # true only on magnetite
  lighthouses  = [ "10.10.0.1" ];
  relays       = [ "10.10.0.1" ];
  # Becomes staticHostMap = { "10.10.0.1" = [ "<vps-ip>:4242" ]; }
  # This is how every member finds the lighthouse before the mesh exists.
  lighthouseEndpoint = "<vps-ip>:4242";
  listenPort   = 4242;           # 0 on roaming laptops
  punchy       = true;           # punch + respond, members behind a router
  routeLan     = true;           # scheelite only: -unsafe-networks cert, local_cidr rule, NAT
  lanSubnet    = "10.0.10.0/24";
  useLanRoute  = false;          # roaming laptops: install the unsafe_route
  lanDns       = null;           # roaming laptops: "10.0.10.111", adds the DNS unit
  autoStart    = true;           # false on travelling laptops if wanted, see below
  groups       = [ "admin" ];
};
```

The host key path comes from sops. The CA certificate and the host
certificates are plain files in the repo.

## Secrets

sops-nix, unchanged in shape: one encrypted `secrets/<host>.yaml` per host,
decryptable by the YubiKey PGP key and by an age key derived from the
host's SSH host key.

State of the repo on 2026-12-20: only scheelite has a secrets file and
`sops.enable = true`. argentite and malachite are registered recipients in
`secrets/.sops.yaml` and have no files. ilmenite and cassiterite are not
registered.

| Host        | Key                   | Work needed                                                             |
| ----------- | --------------------- | ----------------------------------------------------------------------- |
| scheelite   | `nebula/host-key`     | new entry in the existing file                                          |
| `magnetite` | `nebula/host-key`     | register the host, new file `secrets/magnetite.yaml`                    |
| argentite   | `nebula/host-key`     | new file, enable sops                                                   |
| ilmenite    | `nebula/host-key`     | register the host (`ssh-to-age` on its host key), new file, enable sops |
| malachite   | `nebula/host-key`     | later, when it joins: new file, enable sops                             |
| cassiterite | `nebula/host-key`     | later, when it joins: register the host, new file, enable sops          |
| (offline)   | Nebula CA private key | PGP-only, no host recipient, own creation rule                          |

The default `sshHostKeyPath` works where a host persists
`/etc/ssh/ssh_host_ed25519_key` through impermanence. Verified for the four
hosts that existed on 2026-09-20, and for ilmenite on 2026-12-20 (`nix eval`
of its persisted files). argentite's registered recipient still matches its
host key (checked on argentite, 2026-12-20).

Never decrypt a secrets file to check a declaration. Use
`nix eval .#nixosConfigurations.<host>.config.sops.secrets."nebula/host-key".path`.

## Per-host deployment

| Host            | What is deployed                                                               | Notes                                                      |
| --------------- | ------------------------------------------------------------------------------ | ---------------------------------------------------------- |
| `magnetite`     | Nebula (lighthouse + relay), host config, secrets file                         | New NixOS host                                             |
| scheelite       | Nebula member, `-unsafe-networks` cert, `local_cidr` rule, NAT, forward policy | No change to AdGuard, Caddy or any service module          |
| argentite       | Nebula member                                                                  | Desktop, stays home. Must stay up to be reachable remotely |
| ilmenite        | Nebula member, LAN route, DNS unit, `listen.port = 0`, not started at boot     | Travelling laptop. Not yet a sops recipient                |
| phone (Android) | Mobile Nebula app, manual                                                      | Outside Nix entirely                                       |
| malachite       | as ilmenite                                                                    | Later. In no phase below                                   |
| cassiterite     | as ilmenite                                                                    | Later. In no phase below. Not yet a sops recipient         |

The owner applies every NixOS change on the hosts. Nothing here is deployed
remotely by an assistant.

### Phones

Install Mobile Nebula (Defined Networking) from the Play Store; the phone
is Android. It is the only way to run Nebula on a phone. Enrolment keeps the
private key on the device:

1. The app generates its own keypair.
1. Copy the public key out of the certificate screen.
1. Sign on the CA machine:
   `nebula-cert sign -in-pub <file> -name <phone> -networks 10.10.0.10/24 -groups admin`.
1. Paste the certificate and the CA certificate back into the app.
1. Enter the lighthouse address, the `10.0.10.0/24` route, and
   `10.0.10.111` as DNS resolver. The app has no relay setting and needs
   none, see "Nebula settings per role".

Nothing secret is transferred and nothing goes into sops.

A phone has no route metric. While the app is on, traffic for
`10.0.10.0/24` goes into the tunnel at home too. See assumption 9.

### Nebula on a laptop at home

The route metric means the tunnel is not in the path at home on VLAN 10,
and the DNS unit registers the same server the LAN already hands out. So
leaving Nebula running is harmless. If the owner wants it off anyway, in
increasing order of machinery:

1. `systemctl stop nebula@homelab` by hand.
1. `autoStart = false` on travelling laptops
   (`systemd.services."nebula@homelab".wantedBy = mkForce [ ]`).
1. A NetworkManager dispatcher script
   (`networking.networkmanager.dispatcherScripts`) that starts or stops the
   unit based on whether the host holds a `10.0.10.x` address.

Decided by the owner on 2026-12-21: option 2 on every laptop. Nebula does
not start at boot there. `sudo systemctl start nebula@homelab` starts it
and `sudo systemctl stop nebula@homelab` stops it. scheelite, argentite
and the VPS always run it. While it is off on a laptop, nothing on
scheelite is reachable from outside the house, the 5 second resolver wait
cannot occur, and `ssh argentite` does not work from that laptop, at home
included. Option 3 is not in the phases below and must never be enabled
on argentite.

On a home network other than VLAN 10 the tunnel is in the path, see
assumption 9.

## Phased rollout

Each phase is independently deployable and leaves a working system.

Roaming members find scheelite through the lighthouse. The lighthouse must
be publicly reachable, so the VPS has to exist before any off-LAN test is
possible. It enters in Phase 1.

### Phase 1 — CA, VPS lighthouse, scheelite and argentite on the mesh

1. Settle open item 3 (the `10.10.0.0/24` check). The address is baked into
   every certificate, so the check comes before the first signature.
1. Add magnetite to `knownHosts` (`forwardAgent = false`) and to `ores.md`.
   Record each member's mesh address in `knownHosts`.
1. Provision the VPS with a minimal NixOS host config, following the
   DigitalOcean runbook (see "The VPS"). Check its private address against
   the mesh range. After first boot, run `ssh-to-age` on its host key and
   add it to `.sops.yaml`, together with the PGP-only rule for the CA key.
1. Generate the CA (`-duration 87600h`). Store its private key in sops
   under that rule.
1. Sign certificates: VPS (`-groups edge`), scheelite
   (`-groups admin -unsafe-networks 10.0.10.0/24`), argentite
   (`-groups admin`).
1. Write `theonecfg.services.nebula`. Commit the CA certificate and the
   host certificates as plain files.
1. Author's call: add a NixOS VM test under `overlays/nixosTests/` (a
   lighthouse, a router with NAT, a gateway member with a LAN-only host
   behind it, a roaming member). It covers what the local test could not:
   the module, the NixOS firewall and `networking.nat`.
1. Add `nebula/host-key` to `secrets/scheelite.yaml`. Create
   `secrets/magnetite.yaml` and `secrets/argentite.yaml`, and enable sops
   on both hosts.
1. Deploy all three. Verify scheelite and argentite reach each other over
   `10.10.0.x`, that each has registered with the lighthouse, that the VPS
   reaches neither, and that the VPS's Nebula comes back after a reboot.

Exposed after Phase 1: UDP 4242 and SSH on the VPS.

### Phase 2 — laptops, routing, DNS, first real remote access

1. `PasswordAuthentication = false` and
   `KbdInteractiveAuthentication = false` in `services.openssh.settings`,
   in the shared profile, so on every host (all `true` on 2026-12-20, by
   `nix eval`). Deployed at home before the laptop's first trip. malachite
   and cassiterite get it when they are next switched on.
1. Register ilmenite in `.sops.yaml`, create its secrets file, enable sops.
1. Sign laptop certificates. Deploy with `unsafe_routes` at metric 2000,
   `listen.port = 0`, `relays`, `punchy`.
1. On scheelite: the `local_cidr` firewall rule, `networking.nat` and the
   forward policy.
1. The DNS unit, on one laptop first.
1. Test from a real off-LAN connection (tether to a phone): resolve
   `grafana.scheelite.dev`, load it, `ssh scheelite`, `ssh argentite`
   (mesh address through the ssh host block), and reach a non-mesh VLAN 10
   host by LAN address (this proves `local_cidr` and NAT).
1. Off-LAN with Nebula stopped: ordinary names still resolve through the
   local network.
1. At home on VLAN 10: the LAN route still wins
   (`ip route get 10.0.10.111`), and `/etc/resolv.conf` lists AdGuard
   first.

Requirements 1, 2 and 5 are met at the end of this phase, for laptops.
Requirement 4's path exists; Immich and Nextcloud themselves stay disabled.

### Phase 3 — phone

1. Sign the phone certificate via the public-key flow above.
1. Configure the app including the DNS resolver, and verify on cellular,
   not wifi. Cellular is the case the DNS setting exists for.
1. At home on wifi with the app on: services still load, and the app's
   connection view shows whether the path is local or relayed (assumption
   9).

Requirements 1 and 2 met for the phone, and requirement 4's path.

### Phase 4 — hardening and monitoring

1. Certificate-expiry metric via node-exporter's textfile collector, plus
   a Prometheus alerting rule at 30 days. There is no Alertmanager in this
   repo and no SMTP relay (issue #53). Until one exists this alert is a
   firing rule on the Alerts page of Prometheus's UI: visible if looked at,
   not pushed to anyone. An earlier version of this line also promised a
   Grafana panel. The repo provisions no Grafana dashboards, so none is
   built (2026-12-20 review).
1. Add a second authorized SSH key as YubiKey-loss insurance. Today
   `nixosModules/users/djacu/module.nix` lists exactly one key. Since
   Phase 2 no host accepts an SSH password, so until the second key exists
   a lost YubiKey leaves the consoles: each machine's own, and the
   droplet's recovery console at the provider. Settled on 2026-12-22
   without a change: the owner has four YubiKeys. A second one was read on
   argentite and has another serial number and the same three keys
   (signature, encryption, authentication) as the one in daily use. The
   one authorized key is therefore accepted from more than one card
   already, and a second card also decrypts the sops files. The other two
   cards were not read. A lost card cannot be shut out alone: the
   authentication key would be replaced on the remaining cards and in
   `nixosModules/users/djacu/module.nix`.

Turning off SSH passwords was the second item of this phase and covered
scheelite only. It moved to Phase 2 and to every host on 2026-12-21.

### At any point after Phase 1 — direct connections (open item 4)

A Hybrid Outbound NAT rule on pfSense with Static Port for scheelite's UDP
4242 lets Nebula move connections off the relay when the other network's
router also keeps ports. It opens nothing inbound. It lives on pfSense,
outside this repository.

## Verification

- `nebula-cert print` on each issued certificate: groups, networks and
  unsafe networks as intended.
- From off-LAN: every `*.scheelite.dev` vhost loads; `ssh` to scheelite and
  argentite works; a non-mesh VLAN 10 host answers by LAN address.
- At home on VLAN 10: `ip route get 10.0.10.111` returns the LAN interface,
  not the tunnel.
- On a laptop off-LAN: `/etc/resolv.conf` lists `10.0.10.111` first while
  Nebula runs, and no longer lists it after `systemctl stop nebula@homelab`.
- From the VPS: `ping 10.10.0.2` fails, and TCP probes of `10.10.0.2` on
  ports 22 and 443 time out. The probes print their exit status, because a
  dropped probe and an open port are both silent otherwise. A LAN address
  is not probed from the VPS: it has no route there, so the probe would
  fail for that reason and show nothing about scheelite's rules. The VM
  test gives its lighthouse that route and checks the refusal.
- From a LAN machine and from a remote laptop: scheelite's TCP 5435 (the
  first Postgres port forward) times out after the gateway role is on.
- On a laptop off-LAN: `nebula ctl print-tunnel` for `10.10.0.2` shows
  whether the path is relayed (no current address) or direct.
- Phone on cellular: names resolve and services load. The app's connection
  view shows whether the path is direct or relayed.

## Local test, 2026-12-20

The private path was run on argentite with nebula 1.12.0 from the flake,
in seven network namespaces: an internet router, the VPS, a home router
with NAT and a drop-by-default firewall, scheelite and a second LAN host
behind it on `10.0.10.0/24`, a carrier router with NAT, and a roaming
laptop behind that. The configuration followed this document: lighthouse
and relay on the VPS with an empty inbound firewall, scheelite with the
`admin` rule and the `local_cidr` rule plus source rewriting toward the
LAN, the laptop with `listen.port: 0`, `relays`, `punchy` and the
`unsafe_routes` entry at metric 2000.

Passed, in all four NAT combinations below:

- The laptop reaches scheelite's mesh address, scheelite's LAN address
  `10.0.10.111`, and the LAN-only host `10.0.10.50`.
- The LAN-only host sees the request as coming from `10.0.10.111`.
- Nebula installs `10.0.10.0/24 dev nebula1 metric 2000`. With a second
  route for the same range at metric 600 or 100, the kernel picks that one.
- A 5 MB download arrives intact.
- The VPS can reach neither scheelite's mesh address nor any LAN address.
- The home router answers nothing from its internet side.
- Without the `local_cidr` rule the mesh address still works and
  `10.0.10.111` does not, which confirms the review finding on 1.12.

Path taken, by how each router handles port numbers:

| Home router      | Carrier router   | Path                                   |
| ---------------- | ---------------- | -------------------------------------- |
| keeps ports      | keeps ports      | starts relayed, direct after 1 to 2 MB |
| randomizes ports | keeps ports      | relayed                                |
| keeps ports      | randomizes ports | relayed                                |
| randomizes ports | randomizes ports | relayed                                |

A connection always starts through the relay, because that path is ready
before the routers have been opened from both sides. Nebula then probes
the direct path every 1000 packets (`counters.try_promote`) and switches
when a probe gets through.

pfSense rewrites the source port of outgoing connections by default
(Netgate documentation, "Outbound NAT"), which is the "randomizes ports"
row. A direct path to scheelite therefore needs a Hybrid Outbound NAT rule
with Static Port for scheelite's UDP 4242, and then works only from
networks whose own router keeps ports. That rule lives on pfSense, outside
this repository. It opens nothing inbound.

Measured on 2026-12-21, and different from that default: the owner's router
keeps the source port of outgoing UDP. Three UDP ports tried from argentite
came out unchanged, and the lighthouse saw scheelite arrive from port 4242.
TCP source ports are rewritten. The owner set the router up that way on
purpose, for other software, so it stays. Two consequences. The home side is already
the "keeps ports" row, so a direct path depends on the other network only,
and no rule has to be added for it. And two members at home cannot both
talk to the lighthouse from the same port: with scheelite and argentite
both on 4242 the lighthouse heard scheelite only, and argentite's
handshakes timed out. argentite therefore listens on 4243. Members on a
random port (laptops, the phone app if it is left on a random port) do not
meet this.

Not covered: a real pfSense, a real phone and carrier, the Mobile Nebula
app, the NixOS firewall and `networking.nat` (the test used hand-written
nftables rules), NetworkManager, DNS, long idle periods, and the NixOS
nebula module (the test used hand-written YAML). A NixOS VM test would
cover the NixOS firewall, `networking.nat` and the module.

Also seen: nebula 1.12 logs a warning when it cannot create
`/var/run/nebula` for its local control socket, and an error when it
cannot set the tun queue length. Both came from running unprivileged in
the test and neither affected traffic. The NixOS module gives the unit a
runtime directory and puts the sockets under it, so the first does not
apply there.

## Remaining assumptions

Each was reasoned and not tested on the real machines when the design
was approved. Those checked since say so, with the date:

1. NetworkManager's route metrics on the laptops are what was observed on
   argentite (600 on wifi) and documented (100 on ethernet). The kernel's
   choice between two metrics, and Nebula installing 2000, are tested.
   Verify in Phase 2 with `ip route get 10.0.10.111`. If it does not hold,
   fall back to `install: false` and manage the route in NixOS. Confirmed
   on ilmenite on 2026-12-22, at home on wifi with Nebula running: the
   route to `10.0.10.111` leaves by the wifi interface.
1. Mobile Nebula's DNS resolver setting works on the phone. The Android
   code path is read in source (release v0.12.0), not run. Verify in Phase
   3 on cellular. If it fails, phone access to named services is an open
   question for the owner. No fallback is agreed. Confirmed on 2026-12-22
   on cellular: Grafana and the Jellyfin app opened by name.
1. Remote traffic to scheelite and the LAN is relayed through the VPS.
   Tested in simulation only, and less certain since 2026-12-21: the
   owner's router turned out to keep UDP source ports (see "Local test"),
   so a direct path can form from a network that keeps them too. The
   owner's cellular carrier is not checked. Phase 2 reads the path with
   `nebula ctl print-tunnel`. On the owner's phone hotspot on 2026-12-22
   both tunnels were relayed, before and after a few minutes of video.
   Remote traffic to argentite's mesh address must not ride inside the
   scheelite tunnel (see "Machine names"). With the firewall rule on
   ilmenite, the same day: full-size pings and ssh between argentite and
   ilmenite on the hotspot work, relayed. The phone itself, on cellular,
   started relayed and moved to a direct connection 18 seconds later
   (scheelite's log). So a direct path does form from that carrier, and
   the laptop behind the phone's hotspot did not get one.
1. The relay and the VPS's transfer allowance are enough for the owner's
   own Jellyfin streaming. On 2026-12-22 a video played for a few minutes
   on the phone's hotspot through the relay. The transfer it uses per hour
   is still not measured. Home upload is the other ceiling.
1. The DNS unit works under NetworkManager on a laptop as it did in the
   sandbox test (see "Away from home"). Confirmed on ilmenite on
   2026-12-22, at home and on a phone hotspot: the LAN resolver is listed
   first about a second after Nebula starts, the local network's servers
   stay behind it, and stopping Nebula removes it.
1. `10.10.0.0/24` collides with no other home VLAN and not with the
   droplet's private address. The home side is confirmed: the owner read
   pfSense on 2026-12-21 and nothing overlaps. The droplet's address is
   checked when the droplet is created.
1. `punchy` is helpful and not harmful behind pfSense. Upstream positions
   it for "difficult NAT".
1. No outside network uses `10.0.10.0/24`. The same rule that lets the LAN
   win at home lets a foreign network with that range win too. Names would
   then point at an address on that network and nothing would load. TLS
   still protects the session, because nobody there holds a
   `*.scheelite.dev` certificate. The range is uncommon. An outside
   network on `10.10.0.0/24` is the other case: the mesh's own route wins
   there, the laptop cannot reach that network's router, and nothing works
   until Nebula is stopped.
1. The wifi network that argentite, ilmenite and the phone join at home is
   VLAN 10 for all three. The owner confirmed on 2026-12-20 that ilmenite
   and the phone join the same wifi network as argentite, and argentite
   holds `10.0.10.87` there. On VLAN 10 a laptop's own LAN route wins and
   Nebula is out of the path. The phone has no route metric: with the app
   on at home its traffic for `10.0.10.0/24` enters the tunnel, and the app
   is expected to reach scheelite's Nebula port directly over the wifi (how
   phone VPN apps work in general, not verified for Mobile Nebula).
   Confirmed on 2026-12-22: at home on wifi with the app on, scheelite's
   log shows the phone's handshake arriving from the phone's own LAN
   address, and Grafana and Jellyfin loaded. A
   machine that later joins from another home network behaves differently:
   the `/24` route into the tunnel beats the default route whatever its
   metric, Nebula's own packets to `10.0.10.111:4242` take that route too
   (inferred from the routing table, not tested), and the connection stays
   relayed through the VPS. The remedy there is Nebula off at home.
1. The phone's Private DNS setting does not send DNS elsewhere. Android's
   Private DNS set to a provider hostname is expected to bypass the app's
   DNS setting; Off or Automatic should not. With the setting at Off or
   Automatic, names resolved through the app on 2026-12-22. A provider
   hostname was not tried.
1. The provider allows inbound UDP 4242 and a NixOS install. Confirmed on
   2026-12-21: NixOS is installed on the droplet, and Nebula on UDP 4242
   serves scheelite and argentite there.
1. The forward policy on scheelite (see "Routing to VLAN 10") lets mesh to
   LAN traffic through and nothing else. Run in the VM test on 2026-12-21:
   with `networking.nat` alone a LAN host reached a private network behind
   the gateway, and with the policy neither the LAN nor the mesh did, while
   mesh to LAN traffic still passed, also after a reboot of the gateway.
   Not yet run on scheelite itself. Phase 2 checks the Postgres port
   forward there.
1. The DNS unit comes back after Nebula restarts or crashes. Run in the VM
   test on 2026-12-21: it returned after `systemctl restart` and after a
   kill of Nebula. Two things seen in that run. Without `interface_order`
   openresolv lists entries by name, so the LAN resolver came second behind
   a local entry whose name sorts before `nebula`. And every change to the
   resolver list restarts nscd, the name service cache. Seven changes
   within a second, which the test makes, hit that unit's start limit and
   left it stopped. One start or stop of Nebula is one change. A Nebula
   that starts cleanly and then crashes three times within ten seconds
   would do the same on a laptop. Nothing guards against that.
1. The reserved address carries Nebula. In simulation it does, once Nebula
   on the VPS is bound to the anchor address. DigitalOcean's documentation
   does not say that a UDP reply sent from the anchor address leaves as the
   reserved address. Checked on the real droplet on 2026-12-21: a UDP
   packet sent from home to the reserved address on port 4242 was answered
   by a program bound to the anchor address, and the answer came back
   through the home router. Nebula has run there since the same day:
   scheelite and argentite both complete handshakes with the lighthouse
   through the reserved address.

## Open items for the owner

1. Settled on 2026-12-20: argentite, ilmenite and one Android phone join
   now. cassiterite and malachite can join later. ilmenite and the phone
   use the same wifi network as argentite at home.
1. Settled on 2026-12-20: the VPS is a DigitalOcean droplet named
   magnetite (iron ore; lodestone, the first compass). See "The VPS".
1. Settled for the home side on 2026-12-21: the owner read pfSense and no
   network there overlaps `10.10.0.0/24`. The droplet's private address
   gets the same check when the droplet is created, before the first
   certificate is signed.
1. Whether to add the static-port rule on pfSense. Measured on 2026-12-21:
   the router already keeps UDP source ports, so the rule looks
   unnecessary. Phase 2 shows whether remote traffic goes direct.
1. The author's calls, each marked where it appears: the laptop DNS variant
   (listed first), SSH on the VPS (public, keys only), `admin` members
   admitting each other on any port, the VM test in Phase 1, keeping the
   `edge` group on the VPS certificate, signing on a workstation, ten-year
   host certificates, machine names through ssh host blocks, and no
   impermanence on the VPS. These were in the design the owner approved on
   2026-12-20. Added by the review the same day and explained to the owner
   on 2026-12-21: the forward policy on scheelite.
1. Settled on 2026-12-21: every machine stops accepting SSH passwords,
   malachite and cassiterite included, in Phase 2.
1. Existing openings on pfSense. The owner's check on 2026-12-21 found a
   VPN server reachable from the internet and port forwards to other
   machines at home, at least one in use, all from before this work and of
   uncertain purpose today. This design neither needs nor touches them.
   They do mean that the benefit named in decision 1, an attack landing on
   the rental and not on the house, holds for what this design adds and
   not yet for the house as a whole. On 2026-12-21 the owner disabled the
   forward that was in use and decided to remove the VPN server. One
   forward of unknown purpose was left to look at.
1. Settled on 2026-12-21: Nebula does not start at boot on laptops. The
   owner starts it by hand. See "Nebula on a laptop at home".

## Out of scope

- Public access for family and friends. Deferred, see Appendix A.
- Cross-VLAN access (VLAN 20 IoT etc.). Needs pfSense rules.
- Immich and Nextcloud, still `enable = false`. This plan makes them
  reachable when enabled. It does not enable them.
- Headscale, Tailscale, and a self-hosted control plane generally. Weighed
  again between 2026-11-29 and 2026-12-20 and not chosen. Reconsider only
  if the Nebula CA proves more burdensome than expected.
- Replacing the Nebula CA with an automated issuance system.
- The NetworkManager auto-toggle for Nebula at home.
- Alertmanager and an SMTP relay (issue #53), which would make the expiry
  alert notify someone.
- Watching the mesh itself. Nothing here reports that the VPS is down or
  that Nebula on scheelite has stopped. At home the laptops bypass the mesh
  by design, so such a failure shows only once the owner is away, when
  scheelite cannot be fixed. Noted in the 2026-12-20 review. The owner
  declined it for now on 2026-12-21.
- A shorter resolver timeout on the laptops. The owner kept the default on
  2026-12-21, see "Away from home".

## Appendix A — Public access for family and friends (deferred)

Deferred on 2026-12-20 with requirement 3. Nothing in this appendix is
built. It was written when public access was part of the main design, so
its section and phase references are to that version of the document.

What it adds to the design above: Caddy on the VPS, two public A records at
Porkbun pointing at the VPS (`jellyfin.scheelite.dev`,
`jellyseerr.scheelite.dev`), a rule for the `edge` group on scheelite, and
the decision that public exposure is limited to Jellyfin and Jellyseerr.

The architecture with the public path:

```
  family / friends                    djacu's laptop + phone
   (any browser, TV)                   (Nebula client)
         |                                     |
         | https, public DNS                   | Nebula
         v                                     |
   +-----------+                               |
   | magnetite |  public IP, Caddy, lighthouse |
   +-----------+                               |
         |                                     |
         | Nebula (edge group, one port only)  |
         v                                     v
   +--------------------------------------------------+
   |  scheelite 10.0.10.111 / nebula 10.10.0.2         |
   |  Caddy :443 -> vhosts -> services on 127.0.0.1    |
   |  Caddy 10.10.0.2:8443 -> jellyfin, jellyseerr only|
   |  gateway to VLAN 10                               |
   +--------------------------------------------------+
```

The edge rule on scheelite's Nebula firewall, if the 8443 listener is
adopted:

```nix
# Edge → the dedicated public listener only. No local_cidr, so this
# matches 10.10.0.2:8443 and nothing routed.
{ port = "8443"; proto = "tcp"; group = "edge"; }
```

With the owner's devices sending all DNS to AdGuard, their own Jellyfin
traffic keeps resolving to `10.0.10.111` and stays on the mesh after the
public records exist. The earlier note that it would go through the VPS no
longer applies.

Assumptions that belong to this appendix:

- VPS bandwidth suffices for family streaming. Depends on the provider. A
  plan with a 1 to 3 TB monthly allowance would bind. Home upload remains
  the real ceiling either way.
- Double TLS (VPS to scheelite over Nebula) has acceptable overhead.
  Expected to be irrelevant next to the home uplink, not measured.

Checks that belong to this appendix:

- From the VPS (edge listener adopted): `nc -vz 10.10.0.2 22` fails,
  `nc -vz 10.10.0.2 443` fails, `nc -vz 10.10.0.2 8443` succeeds, and
  `curl -k --resolve id.scheelite.dev:8443:10.10.0.2 https://id.scheelite.dev:8443/`
  is refused or unmatched. This is the containment assertion.
- From a clean device with no Nebula: `jellyfin.scheelite.dev` and
  `jellyseerr.scheelite.dev` load; `grafana.scheelite.dev` does not
  resolve.

### The open decision: edge listener on 8443

Deferred on 2026-12-20 together with requirement 3. Nothing below is built
until public access is wanted.

Unchanged from the review. Either add a second Caddy listener on scheelite
that serves only Jellyfin and Jellyseerr to the VPS (recommended), or accept
that a compromised VPS can reach every vhost's front door on 443 and remove
the Kanidm gate from Jellyseerr. See "Residual risk". This is needed under
either mesh.

### Residual risk of an edge rule on 443, and the 8443 listener

The first draft claimed a compromised VPS could reach every vhost's front
door but "cannot get past them" because the auth redirect points at
`auth.scheelite.dev`, which the VPS cannot resolve. **That reasoning was
wrong.** A host that can open TCP 443 on `10.10.0.2` does not need DNS: it
can send any `Host:` header it likes. `Host: id.scheelite.dev` reaches
Kanidm's login page directly. So an edge rule on port 443 would give a
compromised VPS a network path to the identity provider — narrower than
publishing Kanidm to the whole internet, but the very exposure the
Jellyseerr section set out to avoid.

**Proposed fix — needs the user's decision:** a second Caddy listener on
scheelite, bound to `10.10.0.2:8443`, that serves *only* the two public
vhosts. The edge firewall rule permits 8443 and nothing else. Then a
compromised VPS can reach Jellyfin and Jellyseerr — full stop — and the
two-service containment claim becomes literally true instead of
approximately true. Sketch:

```
# on scheelite — emitted by the nebula module for each exported service
https://jellyfin.scheelite.dev:8443 {
  bind 10.10.0.2
  import acme_resolvers
  reverse_proxy 127.0.0.1:<jellyfin port>
}
https://jellyseerr.scheelite.dev:8443 {
  bind 10.10.0.2
  import acme_resolvers
  reverse_proxy 127.0.0.1:<jellyseerr port>
}
```

```nix
# 8443 reachable on the tunnel interface only, never on eno1
networking.firewall.interfaces."nebula.homelab".allowedTCPPorts = [ 8443 ];
```

Caddy facts this relies on, verified against the Caddyfile docs: a site
address may carry an explicit port and still gets automatic HTTPS
("Automatic HTTPS is enabled if your site's address contains a hostname");
`bind` "overrides the interface to which the server's socket should bind".
The existing `:443` listener is untouched.

Side effect worth having: the public path never passes through
`forward_auth_kanidm`, because the 8443 sites do not import it. That makes
the Jellyseerr gate question (next section) independent of public access.

If the user declines the 8443 listener, the fallback is the 443 rule plus
the corrected, weaker containment statement above — and the Jellyseerr
forward-auth gate *must* then be removed, because the public path would
otherwise redirect family to `auth.scheelite.dev`.

### The VPS must proxy through scheelite's Caddy, not to service ports

Services bind to `127.0.0.1`. Traffic arriving over Nebula has destination
`10.10.0.2` and cannot reach loopback sockets. So the VPS proxies to
scheelite's Caddy over the mesh — to the 8443 edge listener if adopted,
else to 443.

**Caddy 2.11 changed Host-header behaviour and the flake pins 2.11.4.**
Upstream: "Since Caddy v2.11.0, this is done automatically, so it is no
longer necessary to explicitly override the Host header when proxying to
HTTPS" — meaning that for an HTTPS upstream Caddy now sets `Host` to the
*upstream address*. With `reverse_proxy https://10.10.0.2:8443` that is
`Host: 10.10.0.2:8443`, which matches no vhost on scheelite. The first draft
of this doc would not have worked. The original client Host must be forced
through:

```
jellyfin.scheelite.dev {
  reverse_proxy https://10.10.0.2:8443 {
    header_up Host {host}
    transport http {
      tls_server_name jellyfin.scheelite.dev
    }
  }
}
```

`tls_server_name` "sets the server name used when verifying the
certificate received in the TLS handshake", so the upstream cert (issued
for the name, not the IP) verifies. Traffic is encrypted twice between the
hosts (TLS inside Nebula) — wasteful but harmless.

Jellyfin sits behind two proxies; set its known-proxies list so it trusts
`X-Forwarded-For` from scheelite's Caddy, or its logs and rate limits see
`127.0.0.1` for every family member. Operational detail for Phase 4.

### Jellyseerr and forward-auth

`nixosModules/services/jellyseerr/module.nix` imports `forward_auth_kanidm`
on its `:443` vhost. Jellyseerr also has its own login, authenticating
against Jellyfin (the module bootstraps its admin via
`POST /api/v1/auth/jellyfin`), so today the LAN experience is two logins:
Kanidm, then Jellyseerr.

- **With the 8443 edge listener:** the public path bypasses the gate by
  construction. The `:443` vhost can keep `forward_auth_kanidm` (no change
  to the module, no LAN posture change) or drop it (one login instead of
  two). User's choice; the default in this plan is **keep**, as the smaller
  change.
- **Without the 8443 listener:** the gate must go, or family are redirected
  to `auth.scheelite.dev` and stop dead. Jellyseerr then joins the
  "has its own login, don't stack forward-auth" category alongside
  Jellyfin, Paperless and AdGuard, on the LAN too.

### Caddy module change

`nixosModules/services/caddy/module.nix` hardcodes `acme_dns porkbun` in
`globalConfig`, which would force Porkbun API credentials onto the
internet-facing VPS. The VPS has a public IP and port 80 and can use
HTTP-01 instead, holding no DNS credentials at all.

Needed: an option (e.g. `dnsChallenge`, default `true`) that omits the
`acme_dns` block and the sops template when false. Worth doing on its own
merits — it reduces what a compromised edge leaks. The custom
`caddy.withPlugins` build can stay unconditional; it is harmless on the VPS.

### Rollout phase for public access

1. **Decide the edge listener** (see firewall section). If adopted: add
   `edgeExports` on scheelite, which emits the two `:8443` sites bound to
   `10.10.0.2`, opens 8443 on `nebula.homelab` only, and sets the edge
   firewall rule to 8443. If declined: edge rule on 443, and remove
   `forward_auth_kanidm` from the Jellyseerr module.
1. Add `dnsChallenge` to the Caddy module; deploy Caddy on the VPS with
   HTTP-01 and the two proxy vhosts, **with `header_up Host {host}`**.
1. Jellyfin known-proxies for scheelite's Caddy.
1. Add the two public A records at Porkbun.
1. Verify from a connection with no Nebula client at all.

Requirement 3 met.

## Appendix B — History

Text superseded by the rewrite on 2026-12-20, kept for its evidence. Section
names, item numbers and phase numbers in this appendix refer to the
document as it was before the rewrite.

### Options eliminated, with evidence

**Cloudflare Tunnel.** Two independent disqualifiers. The free plan caps
request bodies at 100 MB, which breaks Immich and Nextcloud uploads from a
phone. And Cloudflare's Service-Specific Terms prohibit serving video
through the CDN on Free/Pro/Business without paid Stream/Images/R2:
"Cloudflare reserves the right to disable or limit your access to or use of
the CDN ... if you use or are suspected of using the CDN without such Paid
Services to serve video or a disproportionate percentage of pictures, audio
files, or other large files." Jellyfin through a Tunnel is precisely the
targeted use.

**Tailscale Funnel.** Its docs state traffic is "subject to
non-configurable bandwidth limits", it serves only `*.ts.net` names (not
`scheelite.dev`), and it listens only on 443/8443/10000.

**Reverse proxy + DDNS (direct port-forward).** Not eliminated on
technical grounds — it works, and is cheaper. Rejected on the user's risk
preference: see "Locked decisions".

**Public URLs behind `forward_auth_kanidm` for personal use.** Eliminated
for the mobile-app requirement. Forward-auth breaks native clients:
jellyfin/jellyfin#16956 exists because Jellyfin's API cannot be used behind
an external auth gateway, and Immich's mobile app has the same problem
behind Authelia/oauth2-proxy (immich-app/immich discussion #3118). Immich's
own OIDC support does not rescue this — that is Immich acting as the
relying party, not a gate in front of it.

(Reopened 2026-11-29: both reasons below were re-examined, see "Open decisions"
item 2.)

**WireGuard for the mesh.** Not eliminated on quality. Rejected because
reaching scheelite directly from a roaming phone requires a UDP port
forward on pfSense plus a DDNS name pointing at the home IP, which gives
back one of the two benefits the VPS exists to provide. The alternative —
relaying personal traffic through the VPS — is worse: a WireGuard relay
decrypts and re-encrypts, so Immich uploads would transit the
internet-facing host in plaintext.

### DNS away from home: the analysis of 2026-11-29

The owner wants to avoid split DNS. The "DNS" section below still chooses
split DNS on every client and rejects publishing the names publicly. That
rejection was too strong.

There are three ways to make a name such as `grafana.scheelite.dev` resolve
on an outside network:

1. A rule on each client: ask AdGuard for `scheelite.dev`, ask the local
   network for everything else. This is split DNS, and it is what the "DNS"
   section describes.
1. Send all DNS through the mesh to AdGuard while connected. Captive
   portals break, and DNS is down whenever the mesh is down.
1. Publish a wildcard record `*.scheelite.dev` with the LAN address
   `10.0.10.111` in public DNS at Porkbun. Every resolver then gives the
   answer AdGuard gives at home. No client configuration, phones included,
   and assumption 2 (the Mobile Nebula DNS setting) stops mattering.

Option 3 fails only on networks that strip private addresses out of DNS
answers (DNS rebinding protection). That filter runs on some routers
(pfSense's resolver, OpenWrt's dnsmasq, some ISP boxes), not on the large
public resolvers. Checked 2026-11-29 from argentite: Cloudflare (1.1.1.1),
Google (8.8.8.8), Quad9 (9.9.9.9), OpenDNS (208.67.222.222), AdGuard DNS
(94.140.14.14) and the AdGuard Home instance on scheelite all return a
private address unchanged.

What is not known is how the networks the owner actually uses behave. Run
this on each outside network (a phone hotspot for the cellular carrier, a
cafe, a relative's wifi):

```
dig +short 10.1.2.3.nip.io
dig +short 10-1-2-3.sslip.io
```

`10.1.2.3` back means the network passes private answers and option 3 works
there. No answer from either means it filters them. nip.io and sslip.io are
public services that answer any such name with the address embedded in it,
so nothing has to be published to run the test. A blocklist can block those
two domains for unrelated reasons, so confirm a failure with a real record
(`rebind-test.scheelite.dev`) before counting it.

Publishing the wildcard puts the LAN address in public DNS. It is already
in this public repository.

Decision pending the test.

### The mesh: notes from 2026-09-21 to 2026-12-20

"Locked decisions" item 2 says Nebula and "Out of scope" excludes
Headscale. The owner asked on 2026-09-21 for Headscale to be weighed, so
this is open again. Tailscale's hosted service is out, because the owner
wants to self-host. Headscale is the self-hosted control server for the
Tailscale clients and would run on the VPS.

The same under both: self-hosted, the home IP stays out of public DNS, one
mesh, the VPS, Caddy on it, the edge listener question, secrets onboarding
on the laptops, the public leg for family, and the DNS question above.

What Headscale removes from this design: the certificate authority and
per-device signing, the lighthouse and `static_host_map` configuration,
relay configuration on both ends, `punchy`, the Nebula firewall rules
including the `local_cidr` rule, and the NAT configuration (a Tailscale
subnet router rewrites source addresses by default). Access control becomes
one policy file. A device joins by logging in once with a pre-auth key. If
split DNS turns out to be needed, Headscale pushes it to every client from
the server, phones included.

What Headscale adds:

- A control server on the public internet. Every client reaches it over
  HTTPS, so it needs a public name, a Caddy vhost and a certificate on the
  VPS, plus a relay (DERP) with its own port. Nebula's public surface is
  one UDP port that drops anything not signed by the CA.
- A database on the VPS to back up, and two packages (headscale and the
  tailscale client) whose versions have to stay compatible.
- Upgrade work. Every minor release from 0.27 to 0.29 carried a migration
  or a breaking change, each raised the minimum client version, and since
  0.29 minor versions cannot be skipped (release notes re-read 2026-11-29;
  the earlier text said "0.27 to 0.30", but 0.30 does not exist and 0.29.8
  is the latest). Minor releases have come about every four to five months.
  The pin has headscale 0.29.7 and tailscale 1.104.6. Nebula had two
  breaking changes that touch this design
  between 1.7 and 1.10. The pin has since moved to 1.12.0; the breaking
  changes listed in the 1.11.0 and 1.12.0 release notes do not affect
  anything this design uses.
- A laptop at home sends LAN traffic through scheelite instead of directly
  (tailscale/tailscale#12248, still open on 2026-11-29). Nebula's route
  metric avoids that.
- Trust in the control server. The control server decides which devices
  are in the network, so whoever controls it can add a device. Tailscale's
  answer to that is Tailnet Lock, which Headscale does not implement
  (juanfont/headscale#1307, open on 2026-11-29). A break-in at the VPS
  would therefore let the intruder join the network. With Nebula the
  signing key is not on the VPS.

The cost of Nebula that never goes away is the CA: every new device needs a
certificate signed with the YubiKey, and certificates expire.

Recommendation recorded on 2026-09-21: Nebula. Its difficulty is paid once,
in Nix configuration that stays put, while Headscale's is paid at every
upgrade and adds an internet-facing control server. Headscale is a
reasonable choice if the CA and the signing are the part the owner least
wants to own. Decision pending. The DNS test feeds into it, because
centrally pushed split DNS is Headscale's main advantage if option 3 fails.

#### WireGuard, reopened 2026-11-29

"Options eliminated" rejects WireGuard for two reasons. The owner asked
why, and neither reason holds up as written:

- "A WireGuard relay decrypts and re-encrypts, so Immich uploads would
  transit the internet-facing host in plaintext." Overstated. A hub removes
  only the WireGuard layer. Everything here is HTTPS to Caddy or SSH
  underneath, so a hub would see who talks to whom and how much, not the
  content. The real weakness of a plain hub is that scheelite cannot tell
  the VPS from the devices behind it, so a compromised VPS could pose as a
  personal device on the network.
- "The alternative is a UDP port forward on pfSense plus a DDNS name." Not
  the only alternative. A third layout was not considered: an end-to-end
  WireGuard tunnel between each personal device and scheelite, carried
  inside a tunnel that scheelite opens outward to the VPS. The VPS forwards
  sealed UDP packets with one NAT rule. It holds no key for the inner
  tunnel, no port is open at home, and no name points at the house. The
  article cited for the first reason proposes this same fix.

That layout was tested on 2026-11-29 in three network namespaces on
argentite (phone, VPS, home). The phone reached a service on home's LAN
address knowing only the VPS address. A 20 MB transfer arrived intact with
the inner MTU at 1340. The VPS could reach neither the inner network nor
the LAN address. Home answered nothing on its internet side. The tunnel
survived the phone changing address. Not covered by the test: a real NAT
router, a real phone and carrier, long idle periods, and the VPS's UDP
connection tracking under real traffic.

Compared with Nebula, WireGuard in this layout removes the certificate
authority, signing and expiry, the lighthouse, relay and `punchy` settings,
the Nebula firewall with its `local_cidr` rule, and `unsafe_routes`. Keys do
not expire. The phone apps are mature and have a DNS setting. Two
interfaces on scheelite (`wg-edge` for the VPS, `wg-admin` for personal
devices) give per-role firewalling with ordinary NixOS firewall options.

What it costs:

- All personal remote traffic passes through the VPS, sealed. It uses VPS
  bandwidth and takes the detour. Nebula connects devices directly when
  hole punching works.
- No device-to-device links. Reaching argentite from a laptop goes through
  scheelite as the gateway, which this design already includes.
- Adding a device means adding its public key to scheelite's configuration
  and deploying scheelite. With Nebula it is a signature and no deploy.
- A tunnel inside a tunnel between the VPS and scheelite, so the inner MTU
  has to be set.
- The at-home question is the same as Nebula's. Laptops need a route metric
  above NetworkManager's. Phones need the tunnel off at home, or an
  on-demand rule, or their LAN traffic detours through the VPS.

No recommendation stands. On 2026-11-29 the owner asked for the whole trade
to be redone from the requirements, with every option weighed again. The
notes above are inputs to that trade, not its result.

#### Decision, 2026-12-20

With the rented server confirmed (see "Requirements"), five options were
laid out for the owner side by side:

| Option                        | If the VPS is broken into              | Path of the traffic                | Adding a device               | Upkeep                              |
| ----------------------------- | -------------------------------------- | ---------------------------------- | ----------------------------- | ----------------------------------- |
| Nebula                        | No way into home                       | Direct when possible, else relayed | Sign a certificate            | Own CA and certificates             |
| WireGuard, VPS as hub         | Intruder is inside the private network | Always through the VPS             | Edit config, deploy the VPS   | Very little                         |
| WireGuard, VPS forwards       | No way into home                       | Always through the VPS             | Edit config, deploy scheelite | Little, one tunnel inside another   |
| Headscale                     | Intruder can add a device              | Direct when possible, else relayed | Log in once in the app        | Server, database, upgrades          |
| Login wall on the VPS, no VPN | Depends on where TLS ends              | Always through the VPS             | Nothing to install            | Every login page faces the internet |

The login wall does not cover SSH, and the Jellyfin apps cannot pass one
(jellyfin/jellyfin#16956 was closed as not planned on 2026-05-29).

The owner chose Nebula. The owner did not state a reason, so none is
recorded here. "Locked decisions" item 2 stands again.

One cell of that table was tested the same day and needs a correction, see
"Local test": the direct path depends on both routers. With pfSense's
default outbound NAT the traffic stays relayed through the VPS.

### Superseded: split DNS with systemd-resolved

**This repo configures DNS on exactly one host: scheelite.**
`theonecfg.networking.basic-network` sets only `networking.useDHCP = true`
and enables NetworkManager. No laptop sets `networking.nameservers`, and
`services.resolved` is not used anywhere.

Laptops therefore learn `10.0.10.111` from **pfSense's DHCP**, which is a
router setting outside this repo. That does not travel. On a café network a
laptop gets the café's resolver, and `grafana.scheelite.dev` does not
resolve at all — the mesh would be up and useless for anything but raw
addresses.

(Superseded: this rejection was too strong, see "Open decisions" item 1.)

Rejected fix: publishing `*.scheelite.dev → 10.0.10.111` in public DNS so
no client config is needed. DNS rebinding protection strips RFC1918
addresses out of public DNS answers and is default-on in pfSense and
standard in dnsmasq (`--stop-dns-rebind`), Unbound (`private-address`) and
AdGuard Home. It would be silently filtered on arbitrary networks, which is
precisely where it is needed.

Chosen fix: per-interface split DNS on each NixOS client, so that only
`scheelite.dev` queries go to AdGuard and everything else keeps using the
local network's resolver:

```nix
services.resolved.enable = true;
networking.networkmanager.dns = "systemd-resolved";

systemd.services."nebula-dns@homelab" = {
  wantedBy = [ "nebula@homelab.service" ];
  after    = [ "nebula@homelab.service" ];
  serviceConfig.Type = "oneshot";
  script = ''
    resolvectl dns    nebula.homelab 10.0.10.111
    resolvectl domain nebula.homelab '~scheelite.dev'
  '';
};
```

Consequences to note:

- This enables systemd-resolved on hosts that do not use it today, and
  switches NetworkManager to it as the DNS backend. A real change to the
  DNS stack on those machines, not a no-op.
- Split rather than wholesale redirection is deliberate: sending *all*
  queries to AdGuard would break captive portals and would take DNS down
  entirely whenever the mesh is down.
- At home the query to `10.0.10.111` takes whichever path the routing
  table picks — LAN by metric, or the tunnel if resolved binds the query
  to the link. Either reaches AdGuard; the difference is cosmetic. If
  Nebula is stopped at home, the link-scoped DNS config disappears with
  the link and the DHCP-provided `10.0.10.111` takes over. Same answer.
- `resolvectl` needs the tun device to exist; ordering after the Nebula
  unit should suffice but may need a short wait. Implementation detail to
  settle during Phase 2.
- Alternative if systemd-resolved proves disruptive: NetworkManager's
  dnsmasq backend with `server=/scheelite.dev/10.0.10.111`. Same outcome,
  different machinery.

Phones use Mobile Nebula's own DNS resolver setting instead, which is
wholesale rather than split — all queries go to AdGuard while the tunnel is
up. Acceptable on a phone, and it brings ad-blocking along, but it does
mean phone DNS depends on the mesh being up.

Two assumptions were tied to this approach and went with it: that enabling
`services.resolved` on the laptops is non-disruptive, and that
systemd-resolved does not bind link-scoped queries to the tun interface.

### Review log

**2026-09-20 adversarial pass.** Every claim not already on the assumptions
list was re-checked against the repo, nixpkgs (nebula 1.10.3, caddy 2.11.4),
and upstream docs. Found and corrected in this revision:

| Severity                | Finding                                                                                                                                         | Fix                                                                 |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------- |
| **Blocking**            | Nebula ≥ 1.10 inbound rules match only the overlay IP; the admin rule as written dropped all traffic to `10.0.10.111`, i.e. every named service | `local_cidr = "10.0.10.0/24"` rule added                            |
| **Blocking**            | Caddy ≥ 2.11 rewrites `Host` to the upstream address for HTTPS upstreams; VPS→scheelite proxy would match no vhost                              | `header_up Host {host}`                                             |
| **Blocking**            | Phases 1–3 scheduled off-LAN testing before any publicly reachable lighthouse existed; impossible                                               | VPS lighthouse moved to Phase 1                                     |
| **Wrong claim**         | "VPS cannot get past the auth wall because it cannot resolve `auth.scheelite.dev`" — a host with a TCP path needs no DNS, it sets `Host:`       | Analysis corrected; 8443 edge listener proposed (**open decision**) |
| **Gap**                 | Relay configured on the VPS only; clients must also list it or fallback never happens                                                           | `relays` on every client                                            |
| **Gap**                 | Expiry "alert" promised loudness; no Alertmanager or SMTP exists in the repo                                                                    | Stated honestly; tied to smtp-relay note                            |
| **Gap**                 | `punchy`, `listen.port = 0` for roaming, relay client side — all missing from the sketch                                                        | Settings-per-role table added                                       |
| **Inaccuracy**          | Nebula address presented as a config option; it is baked into the cert                                                                          | Clarified                                                           |
| **Inaccuracy**          | "17 vhosts import forward_auth" (15; grep matched comments); "20 services" (23 vhosts); redundant `ip_forward` sysctl                           | Corrected                                                           |
| **Understated**         | "Nothing exposed until Phase 4" — UDP 4242 is on the internet from Phase 1                                                                      | Stated                                                              |
| **Unlisted assumption** | `10.10.0.0/24` free of other VLANs; `punchy` necessity; resolved link binding                                                                   | Added as 7–9                                                        |

(2026-11-29: two more decisions are open, see "Open decisions".)

**Still open for the user:** adopt the 8443 edge listener (recommended) or
accept the weaker 443 containment and remove Jellyseerr's forward-auth gate.

**2026-11-29 resume.** Brought up to date after ten weeks:

- Route metric corrected from 100 to 2000 (assumption 1). NetworkManager
  gives the wifi LAN route metric 600, observed on argentite, so 100 would
  have won at home.
- Assumption 10 added (an outside network that uses `10.0.10.0/24`).
- "Open decisions" section added. It records the DNS correction and the
  Nebula versus Headscale comparison from the discussion after the review
  (and, later the same day, the reopened WireGuard option and its local test),
  which until now existed only in a chat transcript.
- Paths updated for the directory rename (`nixosModules/`,
  `nixosConfigurations/`).
- Pin drift: nebula 1.10.3 to 1.12.0, caddy 2.11.4 to 2.11.9. Re-checked at
  the new pin: the NixOS nebula module's relay and lighthouse options, the
  hardcoded `use_relays`, the listen-port assertion, the tun device name
  and its length assertion, and that the module does not create the tun
  device itself (nebula 1.12 refuses a device that already exists). Not
  recounted: the vhost numbers in "Context".

**2026-12-20.** The owner chose Nebula after the redone trade ("Open
decisions" item 2). Public access is deferred with requirement 3
("Scope"). The private path was tested locally on nebula 1.12.0 ("Local
test"), which corrected the claim that personal devices connect directly:
with pfSense's default NAT they stay relayed. Certificate flags updated to
the 1.12 names. The sections below "Requirements" still describe the
public leg in place. They are marked deferred, not rewritten.

**2026-12-20 rewrite.** The owner chose to send all DNS through the mesh.
The document was then rewritten as one design: the private path in the main
body, public access in Appendix A, superseded analysis in this appendix.
Counts in "Context" redone (20 vhosts, 14 behind forward-auth). The laptops
turned out to run openresolv and not systemd-resolved, so the DNS unit uses
`resolvconf`. Phase 5 became Phase 4.

**2026-12-20 builder check.** A reviewer with no context read the main
body as someone who would plan from it. Fixed from its report, each checked
against the repo or the pinned module first: the port-0 check is a warning
and not an assertion; the CA wording contradicted itself and the signing
location was unstated; a sentence in "Module design" contradicted the
sketch below it; the control-socket assumption is answered by the module's
`RuntimeDirectory`. Added: "Machine names" (only `scheelite` resolves by
name today), the VPS's `forwardAgent = false`, host certificate lifetime,
and the case of a laptop at home on a network other than VLAN 10.

**2026-12-20 owner answers.** argentite, ilmenite and one Android phone
join now; cassiterite and malachite later. ilmenite and the phone use
argentite's wifi network at home, so the route metric design applies to
them. DigitalOcean proposed as provider, building on the owner's own
nixos-anywhere runbook for a droplet.

**2026-12-20, later.** DigitalOcean confirmed by the owner. The main body
no longer names the public wildcard record as a fallback for the phone: no
fallback was agreed with the owner, and a failing phone DNS setting now
goes back to the owner as an open question. The phone app's Android DNS
path was read in source and matches the owner's choice. The VPS is named
magnetite.

**2026-12-20 adversarial review.** Five reviewers with no context read
this document and the implementation plan, each from one angle: Nebula and
networking, security, plan against design, fit with the repository, and
operations. Each finding was checked against the repository, the pinned
nixpkgs modules or the Nebula 1.12.0 source before anything changed.
Changed in this document:

- scheelite's gateway role now limits forwarding to mesh-to-LAN.
  `networking.nat` turns forwarding on for the whole host, which would
  have opened the port forwards into the seven Postgres containers.
- The relay rule was misstated. The member being reached lists the relay,
  not the one reaching. The phone app has no relay setting and needs none.
- The check that the VPS cannot reach the LAN could not fail, because the
  VPS has no route there. The VM test now gives its lighthouse that route.
- "What a break-in at the VPS gives" gained what the intruder sees and can
  steer, and what at home depends on the lighthouse.
- Revocation's limits are stated: it needs a deploy at home, the phone app
  has no blocklist, one entry blocks one certificate.
- `ssh argentite` from away runs inside the scheelite tunnel, and at home
  it depends on the lighthouse.
- The DNS sketch lacked a `path`. The droplet's private address needs the
  same collision check as pfSense. The droplet does keep state, its SSH
  host key. The Grafana panel for certificate expiry is not built.
- Open items 6 (password SSH on argentite and ilmenite) and 7 (whether
  pfSense has anything open today) are new and wait for the owner.

Two reviewer claims did not hold. Nebula does log a "(relayed)" marker on
the handshake line, and turning off `PasswordAuthentication` on NixOS also
removes the password prompt that `KbdInteractiveAuthentication` would
offer, because the sshd module ties PAM's password step to it. Both
settings are turned off anyway.

**2026-12-21 owner answers.** Every machine stops accepting SSH passwords,
malachite and cassiterite included, before the first device leaves the
house with a certificate. The setting moved from Phase 4 on scheelite to
Phase 2 in the shared profile. The owner checked pfSense: it has a VPN
server and port forwards from before this work. "Context" and decision 1
no longer say that nothing at home is reachable from the internet; they
say this design adds nothing that is. Open item 7 records it.

**2026-12-21, later.** The owner read pfSense: no network there overlaps
the mesh range (open item 3, home side). The owner chose a reserved
address for the VPS. Tested in the namespace setup with a stand-in for the
reserved address: Nebula on the VPS has to be bound to the anchor address,
or no member gets an answer. The 5 second resolver wait stays, since it
cannot occur while Nebula is stopped. No alert for the mesh itself for
now. The owner disabled one port forward on pfSense and is removing the
VPN server there. Open item 8 is new: whether Nebula on the laptop starts
at boot.

**2026-12-21, open item 8.** Nebula does not start at boot on laptops; the
owner starts it by hand.
