# Why Not a Flake

This repo is pinned by [tack](https://github.com/manic-systems/tack), shaped by a vendored copy of [sprinkles](https://codeberg.org/poacher/sprinkles), and composed from features and presets. A flake will handle the first two, inputs and outputs respectively, but achieve none of the magical quality of life improvements from the third.

Like I said, flakes bundle input pinning, output schema, and evaluation purity into one thing you CANNOT take apart. All three are useful, yet none of them NEED to be the same thing.

## The Working Copy

Under flakes, evaluation reads a copy of the repository in the Nix store, and that copy is built from what git tracks. So, a file you just wrote does not exist yet as far as the build is concerned.

If I drop a file in the root, never add it, and ask both entry points about it:

```console
$ echo '{ probe = 42; }' > _probe.nix

$ nix eval --impure --expr '(import ./_probe.nix).probe'
42

$ ls "$(nix flake metadata --json | jq -r .path)"/_probe.nix
ls: cannot access '/nix/store/7fmlz1plfihj0knprqv23xmkz89nxcid-source/_probe.nix': No such file or directory
```

Even though it is the same repo and the same file, I get two answers. Plain `import` reads the path in front of it. The flake reads `git+file://` and cannot see the untracked file, as if isn't there.

For a config I am editting almost constantly that becomes a `git add` ceremony before every build introducing something new, and a failure where the error names a missing file instead of saying I forgot to snapshot. I am very forgetful, and this got REALLY annoying.

Going pure tack skips this step entirely. `assemble.nix` is a plain Nix file, `import` resolves against the working copy, and the next build sees what I saved. At that point version control goes back to being only version control.

## Pinning, Separately From Output Schema

`flake.lock` is a lockfile that has been welded to an opinionated output schema. tack lets me split them apart.

`.tack/pins.toml` holds the inputs with a `[shorturls]` table and an `[all_follow]` rule; `.tack/pins.lock.json` holds the resolved revisions. There is no follows-graph to hand-write per input, because `all_follow` states it once. Updating inputs becomes `tu`, or `tu nixpkgs` to move just the one pin, `tl` will list which pins have newer upstream without actually changing anything.

The outputs come from sprinkles, which are simply `builtins` located in `lib/sprinkles.nix`. taking a set of `sources` / `inputs` / `outputs` and returning flake-shaped attributes:

```
nixosConfigurations   packages.<system>   devShells.<system>   checks.<system>   apps.<system>
```

So the repo is functionally consumable exactly like a flake would be using -- `nix run .#helium`, or adding it as an input elsewhere to get the wrapped packages -- meanwhile the pinning stays tack's problem. The `flake.nix` on top is three lines that brings `.#` back online when I want it:

```nix
{
  outputs = _: (import ./assemble.nix) { };
}
```

It declares no inputs, which is why there is no `flake.lock` in this repo at all. If you delete it, every build will still work; only `nix build .#` stops.

sprinkles is vendored rather than pinned. I did that because adopting it means it is load-bearing enough that an upstream that move or deletion would take the repo with it, and it is short enough that there is nothing really to gain from tracking it remotely. It is poacher's fork, flattened from two files into one, with an SPDX header on the file and the full text in `LICENSES/` to ensure that credit and attribution is as properly pointed, at least as well as I can.

## What Discovery and Presets Do That the Schema Cannot

A flake's `nixosConfigurations` is a hand-written attribute set. Every host is a key you type out by hand and every host's module list is a list you maintain. Sharing a bundle across hosts while excluding it from one or more is YOUR problem to solve, module by module.

AnomalOS has no host registry. `hosts/` is read off disk, every directory is a host, and every `.nix` beside `metadata.nix` gets imported. Identity gets derived from the directory name, so `mySystem.hostName`, `NH_ATTRP` and the attribute in `nixosConfigurations` cannot drift apart on accident.

It has no module list either. `features/`, `presets/` and `users/` are read off disk the same way, and every module in them is imported on every host. Nothing is excluded by import: a module does nothing until its enable option is on, which is `lib.mkIf` on an option like any other NixOS code.

```nix
config = lib.mkIf config.mySystem.kitty.enable { ... };
```

A preset is the grouping. It is a module that, when `mySystem.presets.gaming.enable` is on, sets a list of those enables with `mkDefault`, and a host says which presets it is, and can turn one thing back off:

```nix
mySystem.presets.desktop.enable = true;
mySystem.kitty.enable = false;
```

This replaced a gate of my own, `only`, which keyed on a static host descriptor and decided what was imported before the module system started. It could include or exclude by host, tag or system, but the exclusion lived inside the module, so a host could not switch one thing back off from its own `host.nix`. The enable option is the idiom everyone's NixOS code already speaks, and it is why the upstream modules for rummage, umbriel and nix-shop can be imported on every host: each does nothing while its own enable is off.

HX99G turns on all five presets and its system and user package lists add up to 329. The same host with only `desktop` on comes to 253, with gamescope, steam, Navidrome, Transmission, SearXNG, kubectl and virt-manager all absent, and with no preset on it is 164 -- with no per-host conditionals written inside the modules that provide them.

## The Trade-off of doing it this way

- `nix flake check` works, but it reads the git snapshot, so it judges what is committed. `ci.nix` is the one that builds everything: `nix-build ci.nix` builds every host on the system that host declares and returns non-zero on the first failure, it has been flattened to `<system>-<host>` so a host with different architecture than the one running it never gets silently skipped.
- Options exist on every host. `mySystem.k8sLab.*` is declared everywhere, so setting it on a host without the `lab` preset is a quiet no-op, where `only` gave an evaluation error.
- There is no `flake.lock` in a consumer's dependency graph. Someone adding this repo as a flake input gets the packages and whatever tack pinned, but with no lockfile to override.
- `nix flake show` and friends still go through git. The `.#` shim resolves as `git+file://`, so those commands see the snapshot rather than the working copy. Builds through `assemble.nix` do not.

See [Architecture](./architecture.md) for how discovery, features, presets and `weegsware` fit together.
