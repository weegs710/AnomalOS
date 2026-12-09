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

  preservation.preserveAt =
    homes
    |> lib.mapAttrsToList (name: home: lib.mapAttrs (_: kept: {users.${name} = kept;}) home.persist)
    |> lib.mkMerge;

  systemd.user.tmpfiles.users =
    homes
    |> lib.filterAttrs (_: home: home.tmpfiles != [])
    |> lib.mapAttrs (_: home: {rules = home.tmpfiles;});
}
