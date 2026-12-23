# Install a DigitalOcean droplet with nixos-anywhere

Procedure for installing `magnetite`, the Nebula lighthouse, onto a DigitalOcean droplet over SSH,
with the droplet still running the stock Ubuntu image it was created from. The procedure was first
executed for a test host in another repository on 2026-11-16 (Socal-Nix-User-Group/socal-nug, pull
request 105) and is adapted here. Why magnetite exists and what it may reach is in
`docs/plans/completed/scheelite-remote-access.md`, section "The VPS".

Unlike the laptop case, the target is not booted from a NixOS installer. Its `/etc/os-release`
has no `VARIANT_ID`, so nixos-anywhere kexecs into a RAM-based installer first. Two consequences
run through everything below: the droplet needs at least 1.5 GB of RAM during the install, and the
installer that does the partitioning is a different NixOS release from the one being installed.

All commands are for the owner, in fish, run from the repo root.

## What makes DigitalOcean different

- **BIOS, not EFI.** Droplets boot with SeaBIOS and `/sys/firmware/efi` does not exist. The host
  uses GRUB on a GPT disk with a 1 MB EF02 BIOS-boot partition. There is no supported way to
  switch a standard droplet to EFI.
- **No DHCP.** Verified with `dhcpcd -T eth0`: it solicits for about twenty seconds, receives no
  offer, and falls back to an IPv4LL address. cloud-init writes a fully static netplan. A host
  left on the NixOS default of `networking.useDHCP = true` installs cleanly and then comes up
  unreachable. Copy the addresses out of the droplet's netplan into the host configuration.
- **No `/dev/disk/by-id`.** DigitalOcean's virtio disks carry no serial. `by-path` is the only
  stable handle, for example `/dev/disk/by-path/virtio-pci-0000:00:06.0`.
- **`/dev/vdb` is not a disk.** It is a 490 K iso9660 `config-2` volume holding cloud-init data.
  Never name it in a disko configuration.
- **Interface naming.** The droplet's own image boots with `net.ifnames=0`, giving `eth0`. NixOS
  would otherwise name the NIC `enp0s3`. The host sets `net.ifnames=0` so the static addresses
  and the interface name agree.

## The three addresses

| Placeholder    | What it is                                                                         | Where it is used                                   |
| -------------- | ---------------------------------------------------------------------------------- | -------------------------------------------------- |
| `<DROPLET_IP>` | The public address the droplet came with. A new droplet gets a new one.            | magnetite's host file, and the install command     |
| `<ANCHOR_IP>`  | A private `10.x` address on `eth0`. Traffic for the reserved address arrives here. | magnetite's host file, and Nebula's listen address |
| `<PUBLIC_IP>`  | The reserved address. It belongs to the account and can move to another droplet.   | The host registry, every member, every `ssh`       |

Every member of the mesh and the phone dial the reserved address, so a rebuilt droplet needs no
change anywhere else. The reserved address is not configured on the droplet. DigitalOcean passes
traffic for it to the anchor address, and a reply only leaves as the reserved address when it is
sent from the anchor address.

## Create the droplet

1. DigitalOcean console: Ubuntu LTS x64 image, Basic shared CPU, Regular, 1 GiB RAM / 25 GB disk,
   region SFO3 (or SFO2), authentication by the YubiKey SSH key, hostname `magnetite`. No backups
   and no cloud firewall. Confirm the price and the transfer allowance on the pricing page first.
1. Networking → Reserved IPs: create a reserved IPv4 address in the same datacenter and assign it
   to the droplet. It is free while assigned.
1. Power the droplet off and resize it to the 2 GiB plan with the disk kept at 25 GB, then power
   it on. The installer needs 1.5 GB of RAM. In the panel (2026-12): Actions → Resize, tick
   "Downscale anytime by keeping the storage size fixed (25 GB)", pick the plan. DigitalOcean's
   documentation calls this a "CPU and RAM only" resize. A disk never shrinks, so the kept disk
   is what lets the droplet be sized back down afterwards. Check that the summary still says
   25 GB before confirming.

## Read the droplet

```fish
ssh root@<DROPLET_IP> 'ip -4 -brief addr show eth0; ip route | grep default; free -m | head -2'
ssh root@<DROPLET_IP> 'ls -l /dev/disk/by-path/; lsblk -o NAME,SIZE,TYPE'
nix shell .#mkpasswd -c mkpasswd -m yescrypt
```

Note the droplet's own address and prefix length, the anchor address (the `10.x` one on `eth0`),
the default gateway, the `by-path` name of the 25 G disk, and the password hash. The password is
for user `djacu` on magnetite. Use one that is used nowhere else: it is typed for sudo on an
internet-facing host at every deploy.

`mkpasswd` asks once and accepts an empty line. Check the hash against the password before it goes
into the host file, with the hash in place of `<HASH>`:

```fish
nix shell .#perl -c perl -e 'system("stty -echo"); print STDERR "Password again: "; chomp(my $p = <STDIN>); system("stty echo"); print STDERR "\n"; print crypt($p, $ARGV[0]) eq $ARGV[0] ? "matches\n" : "DOES NOT MATCH\n"' '<HASH>'
```

It must print `matches`. On the first execution (2026-12-21) the hash was that of an empty
password. The console then let `djacu` in with no prompt, sudo refused the empty password, so
nothing on the host could become root, and the droplet had to be rebuilt and installed again.

These values go into `nixosConfigurations/magnetite/default.nix` and `disko.nix`, and the reserved
address goes into the host registry (`theonecfg/default.nix`) as `publicAddress`.

### Check the anchor address

The anchor address is a `/16`. If it starts with `10.10.`, it contains the mesh range
`10.10.0.0/24`. Stop, destroy the droplet and create it in the other region. This comes before
any certificate is signed, because the mesh addresses are baked into the certificates.

### Check the reserved address with UDP

Nebula will be bound to the anchor address, and DigitalOcean's documentation does not say that a
UDP reply sent from there leaves as the reserved address. In a root shell on the droplet
(`ssh root@<DROPLET_IP>`):

```bash
python3 -c 'import socket; s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind(("<ANCHOR_IP>", 4242)); d, a = s.recvfrom(64); s.sendto(d, a)'
```

It waits for one packet, sends it back and exits. From argentite, at home:

```fish
echo ping | nix shell .#socat -c socat -t3 - UDP:<PUBLIC_IP>:4242
```

Expected: `ping` comes back. The home router only lets the reply in if it arrives from the
reserved address, so this is the whole question. If nothing comes back, check that the stock
image's firewall is off (`ufw status` on the droplet prints `inactive`) and try once more. If it
still fails, stop: the droplet's network setup has to change before the install. DigitalOcean
documents a default route through the anchor gateway for this.

## Prerequisites

Locally, in the repo root on the branch that adds the host:

1. The host is committed, or at least `git add -N`'d. Flakes ignore untracked files, so an
   untracked host file installs the wrong thing or fails to evaluate.
1. `nix build --no-link .#nixosConfigurations.magnetite.config.system.build.toplevel` succeeds.

## Pre-flight

Confirm the droplet still matches the addresses baked into the host. A destroyed and recreated
droplet gets a new address, and installing a stale configuration onto it strands the machine.

Run the two `ssh` commands from "Read the droplet" again. The addresses and the gateway must match
the host's `networking` block, and `free -m` must show about 2 GB. Stop if any differ, and fix the
configuration before going further.

The second command matters as much as the first and is easy to skip. The host also hardcodes a
disk, by PCI path, in its `disko.nix`. That path must still resolve to the large disk. If a
recreated droplet puts the system disk on a different PCI slot, the install either aborts partway
through partitioning or, if the configured path now resolves to `vdb`, hands disko the 490 K
cloud-init ISO and builds a 490 K root filesystem. Confirm the configured `by-path` entry points
at the 25 G disk and not at the tiny one.

## Install

```fish
nix run .#nixos-anywhere -- \
  --no-disko-deps \
  --flake .#magnetite \
  --target-host root@<DROPLET_IP>
```

The install goes to the droplet's own address. Every command after it uses the reserved address,
which also shows that SSH works through it.

`--no-disko-deps` is required here, and not for the reason the upstream documentation gives.

Upstream documents the flag as a memory optimisation for machines around 1 GB. The reason it is
needed on a 2 GB droplet is a version mismatch. Without it, nixos-anywhere uploads disko's own
dependency closure and the partitioning script runs `udevadm` from the nixpkgs this flake is
pinned to, while the kexec installer image is a different NixOS release running an older
`systemd-udevd` (262 against 257 on the first execution). A newer `udevadm settle` against an older
udevd returns before udev has recreated the partition symlinks, and disko then fails:

```
mkfs.ext4 /dev/disk/by-partlabel/disk-main-root
The file /dev/disk/by-partlabel/disk-main-root does not exist and no size was specified.
```

This is deterministic, not flaky. It failed twice in a row, and the symlink is present a moment
later, which is what makes the error misleading. `--no-disko-deps` uploads the partitioning script
without the tool closure it would otherwise run from, so disko falls back to the installer's own
tools and `udevadm` matches the running udevd. It is not literally "the script alone": other
pieces, `disk-deactivate` among them, still run from `/nix/store` on the target.

That trade is only safe if the installer actually carries those tools. Confirm it from the
installer, after the kexec and before re-running the install:

```fish
ssh root@<DROPLET_IP> 'for t in sgdisk partprobe mkfs.ext4 udevadm blkid jq; do printf "%-12s " $t; command -v $t || echo MISSING; done'
```

All six resolved under `/run/current-system/sw/bin` on a stock NixOS installer. Any `MISSING`
means `--no-disko-deps` will fail later and differently, so stop and reconsider.

Run that on the installer, not on an installed host. A minimal NixOS system ships none of
`sgdisk`, `partprobe` or `jq`, so the same command against a finished droplet reports `MISSING`
for three of the six and means nothing at all.

To see the mismatch itself rather than take it on trust, compare the two versions on the
installer:

```fish
ssh root@<DROPLET_IP> 'udevadm --version; pgrep -a systemd-udevd | head -1'
```

The first number is the version disko would use with `--no-disko-deps`; the path in the second
line carries the version of the udevd actually running. They should agree. Without the flag, the
`udevadm` disko uses instead comes from the uploaded closure and will not.

Expect, in order: `Uploading install SSH keys`, `Gathering machine facts`, the kexec and a brief
unreachable window, `Formatting hard drive with disko`, `Uploading the system closure`,
`Installing NixOS`, `installation finished!`, `Rebooting`. In the disko output, confirm it
partitions the `by-path` device named in `nixosConfigurations/magnetite/disko.nix` and never
`vdb`.

If the install fails after disko has already run, the droplet has no bootable system and exists
only as the RAM installer. Do not reboot it. A re-run skips the kexec, because the installer
reports `VARIANT_ID=installer`.

## After the install

The installed system has no root login. The login is `djacu`, with the YubiKey SSH key, at the
reserved address.

Drop the old host key. The installed system generates its own, since `--copy-host-keys` was not
passed, so the entry recorded before the install will mismatch:

```fish
ssh-keygen -R <DROPLET_IP>
ssh djacu@<PUBLIC_IP> 'systemctl is-system-running; findmnt -no FSTYPE /; free -m | head -2'
```

Expected: `running`, `ext4`, about 2 GB of RAM.

The first `ssh` asks to accept a new host key. Before accepting, open the Recovery Console in the
DigitalOcean panel (Settings tab, "Recovery console", Launch Console), log in as `djacu` with the
password from "Read the droplet", and run `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`. The
fingerprint must be the one `ssh` shows. magnetite's sops recipient is derived from this key
below, so a wrong key here would encrypt magnetite's secrets to a stranger. Do not reach for
`StrictHostKeyChecking=no` to get past the prompt.

The console must ask for the password. If it lets `djacu` in without one, the hash in the host
file is that of an empty password: stop and see "Read the droplet".

The panel's other console, the Droplet Console or "Web Console", does not work on this host. It
logs in over SSH through DigitalOcean's agent, which only their own images carry, and fails with
`ssh: unable to authenticate`.

Then check that sudo takes the password:

```fish
ssh -t djacu@<PUBLIC_IP> sudo true; echo "status=$status"
```

Expected: `status=0`.

## Post-install checks

Each line is a command and what it must show. Run them as `ssh djacu@<PUBLIC_IP> '<command>'`.

- `nixos-version` prints the release the flake is pinned to.
- `hostname` prints `magnetite`.
- `findmnt -no SOURCE,FSTYPE /` prints `/dev/vda2 ext4`.
- `lsblk -o NAME,SIZE,PARTTYPENAME /dev/vda` lists `vda1` at 1 M typed `BIOS boot` and `vda2`
  taking the rest.
- `ip -4 -brief addr show eth0` lists the droplet's own address and the anchor address on
  **eth0**. A name like `enp0s3` means `net.ifnames=0` did not take and the host would not have
  come back on its own.
- `ip route | grep default` prints `default via <gateway> dev eth0 proto static`.
- `cat /proc/cmdline` contains `net.ifnames=0`, `console=ttyS0,115200`, and a
  `BOOT_IMAGE=(hd0,gptN)` prefix confirming GRUB booted from the GPT disk.
- `systemctl --failed` prints `0 loaded units listed`.

## Reboot check

The install leaves the machine running a system it never cold-booted. Only a reboot proves GRUB
installed into the BIOS-boot partition and the static networking comes up unaided. Record the
boot id, reboot, wait, and confirm it changed:

```fish
ssh djacu@<PUBLIC_IP> 'cat /proc/sys/kernel/random/boot_id'
ssh -t djacu@<PUBLIC_IP> sudo reboot
# wait for it to answer again
ssh djacu@<PUBLIC_IP> 'cat /proc/sys/kernel/random/boot_id; uptime'
```

`-t` gives sudo a terminal to ask for the password. The boot id must differ and `uptime` must show
a fresh boot. Re-run the post-install checks; every line must still hold. Reconnecting under
host-key verification also confirms the host keys persisted.

## Resize back

Power the droplet off, resize to the 1 GiB plan, and power it on. This is only offered because
the disk was kept at 25 GB on the way up.

```fish
ssh djacu@<PUBLIC_IP> 'free -m | head -2'
```

Expected: about 1 GB. The addresses are unchanged.

## The sops recipient

magnetite decrypts its own secrets with a key derived from its SSH host key.

```fish
ssh djacu@<PUBLIC_IP> cat /etc/ssh/ssh_host_ed25519_key.pub | nix shell .#ssh-to-age -c ssh-to-age
```

The `age1...` line is the `magnetite_host` recipient in `secrets/.sops.yaml`.

## Cleanup

Only once the post-install and reboot checks pass, since a rollback re-runs the install.

```fish
rm -f result                      # if the toplevel was built by hand
rm -f ~/.ssh/known_hosts.old      # written by ssh-keygen -R
```

Nothing needs removing on the droplet. The installed system holds no install-time state: no
passphrase was uploaded, `--extra-files` was not used, and the kexec installer lived in RAM.

magnetite is long-lived. From here on it is deployed like any other remote host:

```fish
nixos-rebuild switch --flake .#magnetite --target-host djacu@<PUBLIC_IP> --sudo --ask-sudo-password
```

## Rebuild magnetite

For a droplet that is lost, broken into, or will not boot. The reserved address stays in the
account, at $5 a month while no droplet holds it, and moves to the new droplet, which must be in
the same datacenter. Everything else about the new droplet is new: its own address, its anchor
address, its gateway and its SSH host key. This can be done away from home.

1. Create the droplet and assign the reserved address to it ("Create the droplet").

1. Read it and run both checks ("Read the droplet").

1. Put the new addresses, and the disk path if it changed, into
   `nixosConfigurations/magnetite/default.nix` and `disko.nix`.

1. Install, reboot, resize back. The new system cannot read its secrets yet, because they are
   still encrypted to the old host key. Until step 6 Nebula does not start, and the checks that
   expect `running` and no failed units do not hold. The login, the filesystem and the address
   checks do.

1. Replace the `magnetite_host` recipient in `secrets/.sops.yaml` with the new one ("The sops
   recipient"), then, from the repo root:

   ```fish
   sops --config secrets/.sops.yaml updatekeys secrets/magnetite.yaml
   ```

   That asks for the YubiKey. Without `--config`, sops looks for its rules file from the current
   directory upwards and does not find the one in `secrets/`.

1. Deploy magnetite, then run the post-install checks in full.

No other host and no phone changes, because they all dial the reserved address, and no certificate
carries an address of the droplet. After a break-in, magnetite also gets a new certificate before
step 4: see "A break-in at magnetite" in `docs/runbooks/nebula-certificates.md`.

## Recovery

When SSH to magnetite fails, the way back in is the Recovery Console in the DigitalOcean panel
(Settings tab, "Recovery console", Launch Console): log in as `djacu` with the password from "Read
the droplet". There is no root password and no root login.

A droplet whose install never booted, or on which sudo does not work, cannot be repaired from
inside. Put the stock image back with Settings → Rebuild (or Actions → Restore base image), which
keeps the droplet's address, and install again. The installed system gets a new SSH host key, so
drop the old entry first with `ssh-keygen -R <PUBLIC_IP>` and compare the new fingerprint as in
"After the install".

## First execution

Recorded so the next run can tell a new problem from a known one. This was the test host in the
other repository, not magnetite.

2026-11-16. Droplet: SFO2, 1 vCPU, 2 GB RAM, 50 GB disk, Ubuntu 24.04.5 LTS. Installed
`26.11.20261030.1c89083 (Zokor)` via a NixOS 25.05 kexec installer.

Three attempts were needed:

1. Failed at `mkfs.ext4`, as described under Install. Diagnosed as a udev timing problem and
   wrongly assumed to be a one-off caused by tearing down Ubuntu's four pre-existing partitions.
1. Failed identically, which ruled out a race and made it deterministic. Root-caused by running
   disko's `sgdisk` sequence by hand, which worked, and then re-running it with the `udevadm`
   from disko's uploaded closure, which reproduced the failure on demand.
1. Succeeded with `--no-disko-deps`.

Attempts one and two each wiped the disk before failing, which is why the Install section says
not to reboot a droplet whose install died after disko ran. The droplet stayed reachable
throughout as the RAM installer, and no droplet had to be recreated.

Two things learned there that the host configuration here already follows:

- `--no-disko-deps` is required, 2 GB of RAM or not.
- `boot.loader.grub.devices` must not be set on the host. disko sets it from the EF02 partition
  (`lib/types/gpt.nix`), and setting it again trips grub's "duplicated devices in mirroredBoots"
  assertion. The host sets `grub.enable` and `grub.efiSupport` only.
