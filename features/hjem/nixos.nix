{
  config,
  inputs,
  lib,
  pkgs,
  ...
}: let
  homes = lib.filterAttrs (_: home: home.enable) config.hjem.users;
in {
  imports = [inputs.hjem.nixosModules.default];

  hjem = {
    clobberByDefault = true;
    specialArgs = {
      inherit inputs;
      inherit (pkgs.weegsware) sources;
    };
  };

  preservation.preserveAt = lib.mkMerge (
    [
      # hjem unlinks removed files by diffing against its last manifest here, which a tmpfs root loses on every reboot
      {"/persist".directories = ["/var/lib/hjem"];}
    ]
    ++ (homes |> lib.mapAttrsToList (name: home: lib.mapAttrs (_: kept: {users.${name} = kept;}) home.persist))
  );

  systemd.user.tmpfiles.users =
    homes
    |> lib.filterAttrs (_: home: home.tmpfiles != [])
    |> lib.mapAttrs (_: home: {rules = home.tmpfiles;});
}
