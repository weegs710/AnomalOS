{
  config,
  lib,
  ...
}: let
  homes = lib.filterAttrs (_: home: home.enable) config.hjem.users;
in {
  options.mySystem.rmpc.enable = lib.mkEnableOption "rmpc";
  config = lib.mkIf config.mySystem.rmpc.enable {
    # set here, not through the home's tmpfiles option: that bridge forces its rules while users.users is built, so a home path in them recurses
    systemd.user.tmpfiles.users =
      lib.mapAttrs (_: home: {
        rules = ["d ${home.directory}/.local/share/rmpc/lyrics 0755 - - -"];
      })
      homes;
  };
}
