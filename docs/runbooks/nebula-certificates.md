# Sign and revoke Nebula certificates

Every device on the homelab mesh holds a certificate: a small file, signed
by the mesh's certificate authority (CA), that states the device's name,
its mesh address and its groups. The other devices trust what the
certificate says because they trust the CA. Whoever holds the CA's private
key can admit a device to the mesh, so that key is the one secret this
runbook handles with care.

The design is in `docs/plans/completed/scheelite-remote-access.md`. The module
that uses the certificates is `nixosModules/services/nebula/module.nix`.

All commands are for the owner, in fish, run from the repo root. The sops
and nebula-cert command forms were checked on 2026-12-20 and 2026-12-21
with a throwaway key.

## What is stored where

| Thing                      | Place                                               | Secret |
| -------------------------- | --------------------------------------------------- | ------ |
| CA certificate             | `nixosModules/services/nebula/pki/ca.crt`           | no     |
| A member's certificate     | `nixosModules/services/nebula/pki/<name>.crt`       | no     |
| CA private key             | `secrets/nebula-ca.yaml`, key `nebula/ca-key`       | yes    |
| A NixOS host's private key | `secrets/<host>.yaml`, key `nebula/host-key`        | yes    |
| A phone's private key      | on the phone only, it never leaves the app          | yes    |
| Revoked certificates       | `blocklist` in the module, one fingerprint per line | no     |

The CA key is encrypted to the owner's PGP key only, which lives on the
YubiKey. No host can decrypt it. A host's own key is encrypted to the
owner's PGP key and to that host.

## Setup, at the top of every session

```fish
nix shell .#nebula .#sops .#jq
set w (mktemp -d -p /dev/shm nebula.XXXXXX)
```

`$w` is a directory in memory, not on disk. It holds the CA key and new
host keys unencrypted while the session lasts, and any process that runs
as the owner's user can read it. Close agent sessions on the workstation
before starting. If the shell exits before the cleanup line at the end,
remove `/dev/shm/nebula.*` by hand.

## Create the CA (once)

```fish
mkdir -p nixosModules/services/nebula/pki
nebula-cert ca -name theonecfg -duration 87600h -out-crt nixosModules/services/nebula/pki/ca.crt -out-key $w/ca.key
printf 'nebula:\n    ca-key: placeholder\n' > secrets/nebula-ca.yaml
sops --config secrets/.sops.yaml encrypt -i secrets/nebula-ca.yaml
grep -c 'recipient: age1' secrets/nebula-ca.yaml
jq -Rs . < $w/ca.key | sops set --value-stdin secrets/nebula-ca.yaml '["nebula"]["ca-key"]'
```

The `grep` must print `0`: the CA file has no host recipient. If it prints
anything else, stop before the last line puts the key in.

`nebula-cert ca` writes the key first and refuses to overwrite it, so a
failed run needs `rm $w/ca.key` before the retry.

`87600h` is ten years. Every certificate signed by this CA ends when the CA
does, see "Expiry".

## Load the CA key

In every later session, before signing:

```fish
sops decrypt --extract '["nebula"]["ca-key"]' secrets/nebula-ca.yaml > $w/ca.key
```

This asks for the YubiKey.

## Sign a NixOS host

Name, mesh address and extra flags come from the table.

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

Members admit traffic from certificates in the group `admin`. magnetite is
in `edge`, a group no rule names, so it can introduce and relay but reach
nothing. `-unsafe-networks` is what lets scheelite pass traffic on to the
home LAN.

Store the host key. If `secrets/<host>.yaml` does not exist yet:

```fish
printf 'nebula:\n    host-key: placeholder\n' > secrets/<host>.yaml
sops --config secrets/.sops.yaml encrypt -i secrets/<host>.yaml
```

Then, for every host:

```fish
jq -Rs . < $w/<host>.key | sops set --value-stdin secrets/<host>.yaml '["nebula"]["host-key"]'
```

## Sign a phone

The private key never leaves the phone. Load the CA key as above, save the
public key shown by the Mobile Nebula app as `$w/phone.pub`, then:

```fish
nebula-cert sign -ca-crt nixosModules/services/nebula/pki/ca.crt -ca-key $w/ca.key \
  -in-pub $w/phone.pub -name phone -networks 10.10.0.10/24 -groups admin \
  -out-crt nixosModules/services/nebula/pki/phone.crt
```

Further phones take the next addresses above `10.10.0.10` and their own
names.

## Check a certificate

No secret is involved.

```fish
nebula-cert print -json -path nixosModules/services/nebula/pki/<name>.crt | jq '.[0].details'
```

## End of every session

```fish
rm -r $w
git add nixosModules/services/nebula/pki secrets
```

## Revoke a certificate

A revoked certificate is one the hosts refuse although its signature is
still good. Hosts know it by its fingerprint.

```fish
nebula-cert print -json -path nixosModules/services/nebula/pki/<name>.crt | jq -r '.[0].fingerprint'
git rm nixosModules/services/nebula/pki/<name>.crt
```

Add the 64 hex characters to `blocklist` in
`nixosModules/services/nebula/module.nix`, then deploy every host that
stays on the mesh, scheelite and magnetite first. One entry blocks one
certificate, not a name or a key.

A NixOS host whose certificate file is gone does not evaluate while it
still enables Nebula. Either it gets a new certificate in the same change
("Replace or renew a certificate"), or it leaves the mesh: turn off
`theonecfg.services.nebula.enable` on it, and
`theonecfg.services.sops.enable` if nothing else there uses sops.

Deploy scheelite while at home. Away from home the deploy travels through
the mesh and restarts Nebula on the way.

## A lost or stolen device

1. If another member is at hand (a laptop away from home, or any machine
   at home), stop Nebula on the home machines first. This ends every
   tunnel into the house, including yours:

   ```fish
   ssh -t argentite sudo systemctl stop nebula@homelab
   ssh -t scheelite sudo systemctl stop nebula@homelab
   ```

1. Power off the droplet in the DigitalOcean panel. This works from any
   browser. It stops every relayed connection and every new one. It does
   not end a direct tunnel that is already up: a device that reached
   scheelite directly keeps that tunnel while its network stays the same,
   and the phone gets a direct tunnel on cellular within seconds. That is
   why step 1 comes first when it is possible, and has to follow as soon
   as it is.

1. At home: revoke the device's certificate as above, deploy scheelite,
   argentite and ilmenite, and start Nebula again where step 1 stopped it
   (`sudo systemctl start nebula@homelab`).

1. Only then power the droplet on and deploy magnetite.

1. For a NixOS device also turn off its Nebula and sops options or remove
   the host from the repo, remove its recipient and its rule from
   `secrets/.sops.yaml`, and delete its secrets file.

The phone app has no blocklist setting, so a phone never refuses a revoked
certificate itself. The hosts do.

## Replace or renew a certificate

`nebula-cert sign` refuses to overwrite a certificate file. The old
certificate stays in git history and stays valid until 2036, so it is
blocked in the same change. In order:

1. Print the old certificate's fingerprint and keep it (the command under
   "Revoke a certificate").
1. `git rm nixosModules/services/nebula/pki/<name>.crt`
1. Sign the new certificate under the same name and store the new key, as
   in "Sign a NixOS host".
1. Add the old fingerprint to `blocklist`.
1. Deploy every host, scheelite and magnetite first.

Between steps 2 and 3 the host does not evaluate. Nothing is deployed in
between.

## A break-in at magnetite

1. Power the droplet off, or destroy it. As with a lost device, this
   stops relayed and new connections and not a direct tunnel that is
   already up. magnetite itself holds no tunnel anyone can use: its
   certificate is admitted nowhere.
1. Give magnetite a new certificate and key, and block the old one:
   "Replace or renew a certificate", without its last step. Storing the
   new key in `secrets/magnetite.yaml` needs only the YubiKey.
1. Rebuild the droplet: "Rebuild magnetite" in
   `docs/runbooks/install-digitalocean-droplet-with-nixos-anywhere.md`.
1. Deploy every host.

## Add a machine

Its mesh address comes from the address plan in the design and cannot
change without signing again. In order:

1. `meshAddress` in the host registry (`theonecfg/default.nix`).
1. A recipient and a rule in `secrets/.sops.yaml`. The recipient comes from
   the machine's SSH host key:
   `nix shell .#ssh-to-age -c ssh-to-age -i /etc/ssh/ssh_host_ed25519_key.pub`.
1. Sign, and store the key.
1. On the host enable `theonecfg.services.sops` and
   `theonecfg.services.nebula`, with `roaming.enable` on a laptop.
1. Deploy.

## Expiry

Every certificate ends with the CA, in December 2036. Before then:

1. Create a second CA.
1. Put both CA certificates in `ca.crt`. Nebula loads every certificate in
   that file.
1. Deploy every host.
1. Sign every member again under the new CA, and deploy.
1. Remove the old CA certificate, and deploy.

## Without the YubiKey

The CA key is encrypted to the owner's PGP key only. Any YubiKey that
carries the same encryption key decrypts it, and the owner has more than
one (a second was read on 2026-12-22). After switching cards, run
`gpg-connect-agent "scd serialno" "learn --force" /bye` so the agent uses
the card that is plugged in.

If every card is gone, the key is recovered with the offline backup of the
PGP key, see `docs/runbooks/renew-yubikey-gpg-subkeys.md`. The owner
confirms once that the backup holds the encryption subkey.
