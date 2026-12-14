{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  dconf = lib.getExe pkgs.dconf;
  keys = "/io/github/htkhiem/Euphonica";

  # euphonica keeps its settings in dconf, so only these keys are written and the rest stay the app's;
  # mpd listens only on its socket, and mpd-mpris already speaks MPRIS for it, so euphonica's own player would be a second one
  seed = pkgs.writeShellApplication {
    name = "euphonica-seed";
    text = ''
      ${dconf} write ${keys}/client/mpd-use-unix-socket true
      ${dconf} write ${keys}/client/mpd-unix-socket "'${config.directory}/.config/mpd/socket'"
      ${dconf} write ${keys}/player/enable-mpris false
      # without these the first-run wizard offers to start a second mpd of its own
      ${dconf} write ${keys}/client/mpd-use-own-server false
      ${dconf} write ${keys}/state/onboarded true
    '';
  };
in {
  config = lib.mkIf osConfig.mySystem.euphonica.enable {
    # dconf is persisted by features/xdg, and euphonica's art and metadata cache sits in ~/.cache, which features/persist puts on /cache
    packages = [pkgs.euphonica];

    systemd.services.euphonica-seed = {
      description = "point euphonica at the mpd socket";
      wantedBy = ["graphical-session.target"];
      serviceConfig = {
        Type = "oneshot";
        ExecStart = lib.getExe seed;
      };
    };
  };
}
