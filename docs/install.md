# Installing

`install.sh` works in two stages. First it builds a plan: which host, which disk each storage pool goes on, and how large the boot and swap partitions are. It checks that plan against what the host's configuration declares, and refuses to go on if the two disagree. Only then does it write to a disk.

Nothing is written until every check has passed and you have confirmed once.

The nixpkgs pin carries a patch, so a machine that has never evaluated this repo has to build the patched copy before anything can be read. `install.sh` does that itself when it needs to. It needs a network connection and takes about a minute.

> **Important**: This config is built for my machine. It might work on yours, it might not.

## Before You Start

**Hardware.** x86_64 with AVX2, BMI2 and XSAVE (`x86_64-v3`, so most CPUs from 2013 onward but not all). The hardware config is AMD-only. On Intel, change `boot.zfs.devNodes` from `"/dev/disk/by-partuuid"` to `"/dev/disk/by-id"` in `hosts/<HOST>/hardware.nix` and drop the AMD microcode, `kvm-amd` and `amdgpu` lines. You want an internet connection and at least 100GB free.

**A host directory.** The installer lists the hosts in `hosts/` and offers "a machine not listed above", which asks for a name, presets, system type and username, then writes `hosts/<NAME>/` for you, and `users/<username>/` too if that user module does not exist yet. To write it by hand instead, create the directory with a `metadata.nix` in it first, see [Architecture](./architecture.md#hosts-are-directories), and enable your user module in that host's `host.nix` (`mySystem.users.<name>.enable = true;`) -- it is the account you will be logging into.

**A hostId.** `metadata.nix` needs 8 lowercase hex characters, different on every machine, because ZFS reads it from `/etc/hostid` to refuse importing a pool that belongs to another host:

```bash
head -c4 /dev/urandom | od -A none -t x4
```

**The live image.** Boot the NixOS installer ISO. It carries every tool the script needs: `nix`, `lsblk`, `jq`, `sgdisk`, `zpool`, `zfs`, `mkfs.fat`, `mkswap`, `blkdiscard`, `mkpasswd`, `nixos-install` and `nixos-generate-config`. If any are missing the script says which and stops. The repo can build its own image with `nix build -f lib/installer-iso.nix config.system.build.isoImage`: it carries these tools and four launchers, Plan Only, Apply Saved Plan, Install and Partition Only.

## Running It

```bash
git clone https://codeberg.org/weegs710/AnomalOS.git ~/anomalos
cd ~/anomalos

./install.sh --save-plan /tmp/plan
```

That asks the questions, runs every check, writes the plan to `/tmp/plan` and exits without touching a disk. Read it, then:

```bash
sudo ./install.sh --plan /tmp/plan
```

`./install.sh` with no arguments does both in one pass: asks, shows the plan, and waits for one confirmation before erasing anything. Planning needs no root, but the step that partitions does, so run the applying forms with `sudo`.

## Options

```
--plan FILE        Use a previously saved plan instead of asking questions.
--save-plan FILE   Build and check a plan, write it to FILE, then stop
                   without touching any disk.
--regenerate       Rewrite the host's hardware.nix from the disks this run
                   creates. Only meaningful for a host that already has one.
--keep-hardware    Leave an existing hardware.nix untouched.
--yes              Do not ask for the final confirmation. Intended for
                   automated runs; it still refuses a plan that fails checks.
--no-install       Partition the disks, create the filesystems and mount
                   them, then stop without building or installing anything.
--no-passwords     Do not ask for account passwords. Accounts without a
                   password file cannot log in. Intended for automated runs.
-h, --help         Show this message.
```

## What It Asks

1. **Which host.** It lists every directory under `hosts/` with its system, read out of `metadata.nix`.
2. **Which disk holds each pool.** The pools come from the host's configuration -- `zroot` and `zgames` for HX99G. One disk per pool; a disk can hold only one. Disks that already carry a ZFS pool are flagged with the pool's name and a warning that choosing it destroys everything on it.
3. **Which disk to boot from.** Only asked when there is more than one pool. Defaults to the disk holding the first pool.
4. **How much swap.** Default 16GiB, on a partition labelled `SWAP`. A host whose configuration declares a swap device keeps it; otherwise it is used during the install and left out of `hardware.nix`.
5. **Encryption.** If yes, each pool is created with `aes-256-gcm` and a passphrase prompt. `boot.zfs.requestEncryptionCredentials` already defaults to `true`, so there is nothing to set unless you turned it off.
6. **Whether to restore `/persist`.** Asked after the confirmation, once the pools exist, and skipped by `--yes`. See below.
7. **Passwords.** Once the disks are written and `/persist` is mounted, one prompt per account the host configures, root and your user, each entered twice. `--yes` does not skip them, `--no-passwords` does. Each is stored as a hash at the path the configuration reads, under `/persist/etc/shadow/`, and a hash that is already there, from a restored `/persist`, is kept.

The boot partition is always 1GiB and is not asked about.

## What It Checks

The plan is checked against `lib/requirements.nix`, which reads the host's evaluated `fileSystems` and reports the pools, datasets, mount points, boot label, `hostId`, substituters and trusted keys the configuration demands.

| Check                                          | Failure                                                                |
| ---------------------------------------------- | ---------------------------------------------------------------------- |
| every pool the config needs has a disk         | names the unassigned pools                                             |
| every dataset the config mounts is in the plan | names them, and says the machine would fail to mount them after reboot |
| the boot label matches                         | names both labels, and says the machine would not boot                 |
| the declared swap device is one the plan makes | names the device, or says the plan sizes swap at 0GiB                  |
| the host has a `hostId`                        | points at `metadata.nix`                                               |
| every disk in the plan is a real block device  | names the path                                                         |

Any failure stops the run and prints how many problems were found. Nothing has been written at that point. The same check runs again after the disks are set up, and failing there stops the run with the disks already written.

## What It Does

1. **Partitions the boot disk.** `blkdiscard`, `sgdisk --zap-all`, then a 1GiB `EF00` boot partition, a swap partition, and the rest as `BF01`. Partition paths are resolved by asking the kernel, since some device families insert a `p` before the number.
2. **Wipes every other pool disk** entirely and gives it one `BF01` partition.
3. **Creates the pools** with `ashift=12`, `autotrim=on`, `compression=zstd`, `acltype=posixacl`, `atime=off`, `xattr=sa`, `normalization=formD` and `mountpoint=none`.
4. **Creates and mounts the datasets** the configuration declares, shallow-first so a deeper mount is never buried under a later one. All `mountpoint=legacy`; NixOS does the mounting.
5. **Runs `nixos-generate-config`** and writes `hardware.nix` if the host has none. If it has one, `--keep-hardware` leaves it, `--regenerate` and a plan for a brand-new host replace it, and otherwise the installer asks. A replaced file is kept at `hardware.nix.replaced`.
6. **Re-reads the configuration** now that the disks exist and re-runs every check, plus a bootability check that the config declares both `/` and `/boot`. A new host starts with a placeholder `hardware.nix` describing the standard layout, so it can be planned before the real one exists.
7. **Installs**:

```bash
nixos-install --root /mnt \
  --file ./assemble.nix --attr "nixosConfigurations.$HOST" \
  --no-root-password --no-channel-copy \
  --option substituters "..." --option trusted-public-keys "..."
```

`nixos-install` always builds with `--store /mnt`, so the build lands on the disks that were just prepared rather than in the installer's RAM; `--file` and `--attr` are there because the repo is not a flake. A plain `nix-build` here instead runs the live image out of memory. The substituters and keys are read out of the host's own configuration, so packages that only exist in a private cache are fetched rather than compiled from source.

## Restoring `/persist`

Before the datasets are created, the installer offers to restore `/persist` from a `zfs send` stream instead of creating it empty.

`/persist` holds the host's age key at `/persist/etc/age/host.key`, and that key is the agenix identity. Restore it and the machine's existing secrets keep decrypting. Create it empty and there is no key at all: nothing generates one, so the machine boots without its secrets until you make one with `age-keygen -pq`, add it as a recipient and rekey, see [Secrets](./secrets.md#adding-a-machine).

```bash
# on the old machine, or from a backup
zfs send zroot/persist@some-snapshot > /run/media/usb/persist.zfs
```

Then answer yes and give the full path when the installer asks.

## After the First Boot

**Set up the YubiKey**, if you have one. The module is always loaded; without one, rename `features/yubikey/nixos.nix` to `_nixos.nix` and rebuild.

```bash
# ~/.config/Yubico is already persisted by features/yubikey/hjem.nix
mkdir -p ~/.config/Yubico
pamu2fcfg > ~/.config/Yubico/u2f_keys
# a second key goes on the same line, so append only its registration part
pamu2fcfg -n >> ~/.config/Yubico/u2f_keys

sudo echo "YubiKey working"   # should ask for the key's PIN, then a touch
```

**Check it came up:** the desktop loads, the network works, `systemctl --user status pipewire`, the YubiKey requires a touch if enabled, and `systemctl --failed` is empty.

**Stop using raw `nixos-rebuild`:**

```bash
nrt   # build and activate, reverts on reboot
nrs   # build, activate, and make it the boot default
```

`nrs` also pushes the system closure to my cachix cache after switching, then pins it there as `current-system` (three revisions). You do not have write access to it, so that step fails on a fork and the rebuild itself is unaffected.

A boot failure after the first successful generation is a boot-menu problem. NixOS keeps the previous generations for exactly this.

## Recovery From a Live Image

```bash
sudo zpool import -f zroot
sudo mount -t zfs zroot/root /mnt
sudo mount /dev/disk/by-label/NIXBOOT /mnt/boot
sudo mount -t zfs zroot/nix /mnt/nix
sudo mount -t zfs zroot/persist /mnt/persist
sudo mount -t zfs zroot/cache /mnt/cache

sudo nixos-enter --root /mnt

nh os switch --file /home/YOUR_USER/anomalos/assemble.nix nixosConfigurations.YOUR_HOST
exit

sudo reboot
```

`nh` takes `--file` and an attribute path here, not a flake reference.

## Testing It Without a Machine

The installer's paths are exercised in throwaway VMs by `lib/vmtest/`, including a real install followed by a reboot from disk. The new-host scenario runs with `--no-install`, so it covers creating a host, planning and partitioning but not the install itself. See [Testing](./testing.md).
