# Extracts the storage a host's config demands, so the installer can refuse to format until the plan satisfies it.
host: let
  outputs = import ../assemble.nix {};
  cfg = outputs.nixosConfigurations.${host}.config;
  lib = (import ../.tack).nixpkgs.lib;

  fsList = cfg.fileSystems |> lib.mapAttrsToList (mountPoint: fs: fs // {inherit mountPoint;});

  zfsMounts = fsList |> builtins.filter (fs: fs.fsType == "zfs");
  datasets = zfsMounts |> map (fs: fs.device) |> lib.unique;
  pools = datasets |> map (d: lib.splitString "/" d |> builtins.head) |> lib.unique;

  byLabel = fsList |> builtins.filter (fs: lib.hasPrefix "/dev/disk/by-label/" fs.device);
in {
  inherit datasets pools;
  mountPoints = fsList |> map (fs: fs.mountPoint) |> lib.sort lib.lessThan;
  # shallow paths first, so mounting in list order never buries a deeper mount
  zfsMounts =
    zfsMounts
    |> lib.sortOn (fs: builtins.length (lib.splitString "/" fs.mountPoint))
    |> map (fs: {inherit (fs) mountPoint device neededForBoot;});
  hostId = cfg.networking.hostId;
  devNodes = cfg.boot.zfs.devNodes;
  # the installer only knows cache.nixos.org, so without these every package from a private cache is rebuilt from source
  substituters = lib.unique cfg.nix.settings.substituters;
  trustedPublicKeys = lib.unique cfg.nix.settings.trusted-public-keys;
  labels =
    map (fs: {
      inherit (fs) mountPoint fsType;
      label = lib.removePrefix "/dev/disk/by-label/" fs.device;
    })
    byLabel;
  tmpfs = map (fs: {
    inherit (fs) mountPoint options;
  }) (builtins.filter (fs: fs.fsType == "tmpfs") fsList);
  neededForBoot = fsList |> builtins.filter (fs: fs.neededForBoot) |> map (fs: fs.mountPoint);
  # the installer writes each hash here, so a machine never installs with a password anyone knows
  accounts =
    cfg.users.users
    |> lib.filterAttrs (_: u: u.hashedPasswordFile != null)
    |> lib.mapAttrsToList (name: u: {
      inherit name;
      file = u.hashedPasswordFile;
    });
  swap = map (s: s.device) cfg.swapDevices;
}
