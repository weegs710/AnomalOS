# Extracts the storage a host's config demands, so the installer can refuse to format until the plan satisfies it.
host: let
  outputs = import ../assemble.nix {};
  cfg = outputs.nixosConfigurations.${host}.config;
  lib = (import ../.tack).nixpkgs.lib;

  fsList = lib.mapAttrsToList (mountPoint: fs: fs // {inherit mountPoint;}) cfg.fileSystems;

  zfsMounts = builtins.filter (fs: fs.fsType == "zfs") fsList;
  datasets = lib.unique (map (fs: fs.device) zfsMounts);
  pools = lib.unique (map (d: builtins.head (lib.splitString "/" d)) datasets);

  byLabel = builtins.filter (fs: lib.hasPrefix "/dev/disk/by-label/" fs.device) fsList;
in {
  inherit datasets pools;
  mountPoints = lib.sort lib.lessThan (map (fs: fs.mountPoint) fsList);
  # shallow paths first, so mounting in list order never buries a deeper mount
  zfsMounts = map (fs: {inherit (fs) mountPoint device neededForBoot;}) (
    lib.sortOn (fs: builtins.length (lib.splitString "/" fs.mountPoint)) zfsMounts
  );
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
  neededForBoot = map (fs: fs.mountPoint) (builtins.filter (fs: fs.neededForBoot) fsList);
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
