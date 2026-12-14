# Architecture

How the repo evaluates, where a module goes, and what gates it. The reasoning behind this shape is in [Why not a flake](./why.md).

## Entry Point

`assemble.nix` is the only entry point. It hands a `sources` / `inputs` / `outputs` set to the vendored sprinkles engine in `lib/sprinkles.nix` and gets back:

| Output                       | What it is                                            |
| ---------------------------- | ----------------------------------------------------- |
| `nixosConfigurations`        | one per host directory under `hosts/`                 |
| `packages.<system>`          | every `features/*/package.nix`                        |
| `legacyPackages.<system>`    | the one shared `pkgs`, with the `pkgs.weegsware` scope |
| `devShells.<system>.default` | `devshell.nix`                                        |
| `checks.<system>`            | `system.build.toplevel` for every host on that system |
| `apps.<system>`              | any `weegsware` package carrying `meta.mainProgram`   |

`flake.nix` is a three-line shim that declares no inputs. It exists so `nix build .#` resolves.

Two lists keep the per-system outputs honest:

- `systems` is what the repo publishes for -- `packages`, `devShells`, `apps`. It is `[ "x86_64-linux" ]`.
- `hostSystems` is computed from the hosts themselves, and `checks` fans out over it. An `aarch64-linux` host gets checked without anyone remembering to widen `systems`.

`pkgs` is built once per system, with `allowUnfree` and the `pkgs.weegsware` overlay, and every host on that system, `packages`, `devShells` and `apps` share that one instance. Hosts receive it as `nixpkgs.pkgs` through nixpkgs' `readOnlyPkgs` module, so a module that sets `nixpkgs.config` or `nixpkgs.overlays` fails evaluation instead of quietly forking a second nixpkgs. A host on a system outside `systems` gets an instance of its own.

`nix-build ci.nix` flattens `checks` to `<system>-<host>` and builds all of it.

## Hosts Are Directories

`hosts/` is read with `builtins.readDir`. Every directory that does not start with `_` is a host, and the directory name is the host name.

```
hosts/HX99G/
├── metadata.nix    system, hostId -- required, never imported as a module
├── host.nix        presets, the user, display, games path, per-host app settings, stateVersion
├── hardware.nix    kernel, filesystems, GPU
├── net.nix         static NIC profile, suricata interface, AdGuard bind addresses
├── input.nix       keyd trackball remap
├── desktop.nix     deploys the per-host umbriel and noctalia config, and the headset reconnect unit
├── umbriel-host.toml, noctalia-host.toml    what desktop.nix deploys
└── zfs.nix         sanoid dataset assignments
```

Every `.nix` beside `metadata.nix` is imported. Files starting with `_` are skipped.

`metadata.nix` declares two things:

```nix
{
  system = "x86_64-linux";
  # ZFS reads this from /etc/hostid to refuse importing a pool owned by another machine, so it must differ per host
  hostId = "fff29759";
}
```

Three more are derived from the directory name, so identity has one source of truth:

```nix
mySystem.hostName = name;
networking.hostId = hostId;
environment.variables.NH_ATTRP = "nixosConfigurations.${name}";
```

`nh` under pure tack reads `NH_FILE` and `NH_ATTRP`, not `NH_FLAKE`. `NH_ATTRP` is the line above; `NH_FILE` points at `assemble.nix` and is set in `users/weegs/nixos.nix`, because the path is under a home directory.

What the host is, in terms of the config, is said in `host.nix` by turning presets on:

```nix
mySystem.presets = {
  desktop.enable = true;
  dev.enable = true;
};
```

### Adding a Host

Make the directory, write `metadata.nix`, drop in a hardware config. Generate a `hostId` with:

```bash
head -c4 /dev/urandom | od -A none -t x4
```

Then run `./install.sh` from the live image, see [Installing](./install.md); for a machine it has not seen it writes the directory for you. A new host also needs an agenix rekey before its secrets decrypt, see [Secrets](./secrets.md).

What the host has to declare depends on its presets. A `server` host must name at least one suricata capture interface, because the nixpkgs module asserts on that: any of `services.suricata.settings.af-packet`, `af-xdp`, `dpdk.interfaces` or `pcap`. HX99G sets `af-packet` in `net.nix`, although it processes packets in nfq mode. It must also set `mySystem.paths.music`, which Jellyfin and Navidrome read (`users/weegs` sets it for HX99G). A host with `mpv` or `heroic` on, as `desktop` and `gaming` do, must set `mySystem.display`, and a host with `heroic` or `es-de` on (or `am2r`) must set `mySystem.paths.games`, because those options have no default and the features that read them fail evaluation without them. `hosts/HX99G/net.nix` and `host.nix` are the examples.

### Guards

Every requirement throws at evaluation:

| Condition                               | Result                             |
| --------------------------------------- | ---------------------------------- |
| no `metadata.nix`                       | throws, naming the directory       |
| no `system`                             | throws                             |
| `hostId` missing or not 8 lowercase hex | throws, with the generator command |
| no modules beside `metadata.nix`        | throws                             |
| two hosts sharing a `hostId`            | throws in `checks`                 |

The collision check lives in `checks` rather than in discovery, so one malformed host directory cannot block every other host's build.

## Features, Presets and Users

`features/`, `presets/` and `users/` are each read by `lib/loadThings.nix`. Every directory in them is one thing, named after the directory, and the files inside say what kind:

| File                      | Becomes                                                                          |
| ------------------------- | -------------------------------------------------------------------------------- |
| `nixos.nix`               | a NixOS module                                                                   |
| `hjem.nix`                | a [hjem](https://github.com/feel-co/hjem) module; a feature's is evaluated inside every user's home, a user's only inside that user's |
| `package.nix`             | `pkgs.weegsware.<name>`, and `packages.<system>.<name>`                          |
| `<kind>-<variant>.nix`    | the same kinds under the name `<thing>-<variant>`, like umbriel's `hjem-session.nix` |

A name starting with `_` is private to its directory and never exported, so `_game-dir.nix` is a helper two files share, and renaming `nixos.nix` to `_nixos.nix` takes that module out for every host.

Every NixOS module in all three directories is imported on every host. Nothing is excluded by import. A module does nothing until its option is on, see below. Presets are NixOS modules only, they have no home part.

System parts go in `nixos.nix`: services, packages, kernel, networking, and the feature's `options.mySystem.<name>.enable`. Anything that lands in `~/.config` or `~/.local/share`, user packages and user units go in `hjem.nix`, beside the config files it deploys. It receives `config` (the home, so `config.user` and `config.directory`), `osConfig` (the NixOS config, which is how it reads its own enable), `pkgs`, `inputs` and `sources`.

```nix
# features/kitty/nixos.nix
{lib, ...}: {
  options.mySystem.kitty.enable = lib.mkEnableOption "kitty";
}
```

```nix
# features/kitty/hjem.nix, trimmed
{lib, osConfig, pkgs, ...}: {
  config = lib.mkIf osConfig.mySystem.kitty.enable {
    packages = [pkgs.kitty];
    xdg.config.files."kitty/kitty.conf".source = ./kitty.conf;
    persist."/persist".directories = [".config/kitty"];
  };
}
```

`packages` land in `users.users.<name>.packages`. `persist.<root>.directories` and `.files`, and `tmpfiles`, are options of the home that `features/hjem` collects into `preservation.preserveAt` and the per-user tmpfiles, because those are system options keyed by user name. A feature says what of its home survives a reboot and never whose home it is.

A feature never names a user. `users/weegs/nixos.nix` defines the account and the system facts that belong to a person -- who may ssh in, who is a trusted nix user, who owns which secret, where the music library is -- and `users/weegs/hjem.nix` lists the home directories that person keeps. A new machine's installer writes the same shape for whatever username it is given.

## Turning Something Off

### `_` Prefix

Rename the file `_nixos.nix` and the module is skipped for the whole repo, on every host. The filename is host-blind, so it cannot mean "on here, off there".

### Enable Options and Presets

A feature is off until its option is on, and the module gates on it with `lib.mkIf`. Where the thing already has an enable -- `services.searx`, `programs.umbriel`, `services.pipewire` -- the feature gates on that instead of declaring a second one, and the preset sets it.

A preset is a module with `mySystem.presets.<name>.enable` that, when on, turns a list of those enables on with `mkDefault`. A host turns the presets it wants on and can turn any one thing inside them back off from `host.nix`:

```nix
mySystem.presets.desktop.enable = true;
mySystem.kitty.enable = false;
```

Gate with `lib.mkIf` on the option, not by keeping a file out of an import list. Upstream modules are imported unconditionally too (agenix, hjem, preservation and the rest), and rummage, umbriel and nix-shop each do nothing while their own enable is off.

The cost is that options exist on every host. `mySystem.k8sLab.*` is declared everywhere, so setting it on a host without the `lab` preset is a quiet no-op rather than an evaluation error.

### What the Presets Turn On

| Preset    | Turns on                                                                                                                                                                                                  |
| --------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `desktop` | desktop, scraping, autotrash, clipboard-bridge, firebot, zennotes, eve-opsec, mpd, kitty, mpv, noctalia, euphonica, wlrwk-umb, gajim, peepers, zed, fresh, clips, vesktop, helium, xdg, plus umbriel, rummage, obs and pipewire |
| `dev`     | dev, android, writing-tools, servers and a few smaller tools, plus nix-shop                                                                                                                               |
| `gaming`  | gaming, d2launcher, dcss, es-de, eve, godot, heroic, mangohud, plus pipewire                                                                                                                              |
| `lab`     | k8sLab, win11Vm                                                                                                                                                                                           |
| `server`  | media-stack, plus searx, adguard home, suricata, dnscrypt, jellyfin, navidrome and transmission                                                                                                          |

2s2h, am2r, dino-recomp, dusklight and zelda3 are features no preset turns on. A host enables one by name, for example `mySystem.zelda3.enable = true;`, and until then the launcher menu does not list it either.

Boot, core, users, net, options, persistence, secrets, YubiKey, sanoid, the TLS store, sshd and hjem itself have no switch, and at user level neither do bash, nushell, vcs, fastfetch and tui-tools. They are true of every machine. Each still owns its own state: sshd opens its port with `openFirewall`, Tailscale opens its own, and the game LAN ports sit in the `gaming` feature with the code that needs them. Nothing is parked in a shared firewall file.

## Options

`features/options/nixos.nix` is the `mySystem` surface every host shares, for identity and the few machine facts features read:

```
mySystem.hostName               default "anomalos", overridden by the derived identity
mySystem.timeZone               default "America/New_York"
mySystem.nushell.extraConfig    default "", appended to the nushell config by features that ship their own commands
mySystem.display.width          no default, primary monitor width in pixels
mySystem.display.height         no default, primary monitor height in pixels
mySystem.display.refresh        no default, primary monitor refresh rate in Hz
mySystem.paths.games            no default, root of the games library mount
mySystem.paths.music            no default, the music library Jellyfin and Navidrome read
mySystem.audio.monitorSource    default null, the PipeWire monitor source visualizers listen to
mySystem.btopPackage            default pkgs.btop, a GPU host can pick a variant
mySystem.presets.<name>.enable  off, declared by presets/<name>
mySystem.users.<name>.enable    off, declared by users/<name>
mySystem.<feature>.enable       off, declared by the feature
```

`display`, `paths.games` and `paths.music` have no default on purpose. A host that turns on a feature reading them has to say what its monitor and mounts are, and `hosts/HX99G/host.nix` and `users/weegs/nixos.nix` do. `nushell.extraConfig` exists because `use` is parse-time in nushell, so a gated feature cannot guard its own import at runtime and appends it here instead. Features also append the nushell aliases they own through it, like `ccl` in `dev`.

Beyond these, `mySystem.k8sLab` in `features/k8s/nixos.nix` and `mySystem.win11Vm` in `features/win11-vm/nixos.nix` carry option trees of their own.

## weegsware

`features/*/package.nix` holds my wrapped packages, such as helium, nushell, steam and firebot. They are one overlay scope on the shared `pkgs`, `pkgs.weegsware`, built with `makeScope` over `newScope` with `inputs` and nvfetcher's `sources` in it, so a package asks for either by name like any `callPackage` argument. Features use them as `pkgs.weegsware.steam`, and `assemble.nix` exposes them as `packages.x86_64-linux.<name>`.

That second half is the point -- they aren't trapped in my system config. Anyone can add this repo as a flake input and `nix run` my version of a package, and `.override` re-tunes them from outside without editing the file.

Some wrap or override nixpkgs packages (steam, nushell) and some build from upstream source (helium, firebot). The from-source ones have their version and hash managed by [nvfetcher](https://github.com/berberman/nvfetcher): config in `nvfetcher.toml`, output in `_sources/generated.nix`, and running `nvfetcher` in the repo bumps them all at once.

## Where a New Thing Goes

A new thing is a directory under `features/`. A service, kernel option or system-wide program goes in its `nixos.nix`. Anything in `~/.config`, or a user package, goes in its `hjem.nix` beside the config files it deploys. It declares `mySystem.<name>.enable`, gates on it, and a preset turns it on. A feature carries its own state: persist entries, uid pins, secrets, firewall ports and units live in the feature that owns them, and `features/persist/nixos.nix` keeps only the state no feature owns. A package I wrap, override or build from source is the feature's `package.nix` when it is worth publishing as an output, and stays in the module that uses it when only this config does. A fact that is true of one machine only goes in `hosts/<HOST>/`, including per-host app config: `hosts/HX99G/desktop.nix` deploys `umbriel/host.toml` and `noctalia/host.toml` from `umbriel-host.toml` and `noctalia-host.toml` there, holding the monitor outputs, lockscreen widgets and per-monitor wallpapers. A fact that is true of one person goes in `users/<name>/`. Reusable operational tooling goes in `lib/scripts/`.

## Layout

```
assemble.nix          the entry point
flake.nix             three-line shim so .# resolves
ci.nix                nix-build ci.nix -- builds every host
devshell.nix          nix-shell devshell.nix
repl.nix              nix repl --expr 'import ./repl.nix {}', with a host loaded
nvfetcher.toml        what nvfetcher tracks; _sources/ holds its output
install.sh            the installer
.tack/                pins.toml, pins.lock.json
lib/sprinkles.nix     vendored flake-output engine
lib/loadThings.nix    reads features/, presets/ and users/ into modules and packages
lib/requirements.nix  extracts a host's storage contract for the installer
lib/installer-iso.nix the recovery and install image
lib/vmtest/           the VM harness, see docs/testing.md
lib/scripts/          reusable tooling: draw.nu, which renders the diagrams
features/             one directory per feature: nixos.nix, hjem.nix, package.nix
presets/              groups of features a host turns on together
users/                one directory per person
hosts/                one directory per machine
secrets/              agenix .age files, agenix-rules.nix, recipients/*.pub
assets/               the SVGs in the README
LICENSE, LICENSES/    MIT, and the terms of the two bundled third-party things
```
