{
  config,
  lib,
  ...
}: let
  homes = lib.filterAttrs (_: home: home.enable) config.hjem.users;
in {
  options.mySystem.mpd.enable = lib.mkEnableOption "mpd";
  config = lib.mkIf config.mySystem.mpd.enable {
    # tmpfiles runs as root, so each home gets its own owned mpd data dir
    systemd.tmpfiles.rules = lib.mapAttrsToList (name: home: "d ${home.directory}/.local/share/mpd 0755 ${name} users -") homes;
  };
}
