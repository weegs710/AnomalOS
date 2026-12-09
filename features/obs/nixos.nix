{
  lib,
  config,
  pkgs,
  ...
}: let
  homes = lib.filterAttrs (_: home: home.enable) config.hjem.users;
in
  lib.mkIf config.programs.obs-studio.enable {
    programs.obs-studio = {
      plugins = [
        pkgs.obs-studio-plugins.obs-composite-blur
        # per-application audio, so game sound is captured and local music is not
        pkgs.obs-studio-plugins.obs-pipewire-audio-capture
      ];
    };

    age.secrets.obs-websocket-password = {
      file = ../../secrets/obs-websocket-password.age;
      # the seed unit runs as the home's user, so the secret must be readable by it
      owner = lib.mkMerge (lib.mapAttrsToList (name: _: name) homes);
    };
  }
