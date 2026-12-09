{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  rmpcOpenScript = pkgs.writers.writeNuBin "rmpc-open" (builtins.readFile ./rmpc-open.nu);
  lyricsScript = pkgs.writers.writeNuBin "rmpc-lyrics" (builtins.readFile ./rmpc-lyrics.nu);
in {
  config = lib.mkIf osConfig.mySystem.rmpc.enable {
    packages = [
      pkgs.rmpc
      pkgs.cava
      lyricsScript
      rmpcOpenScript
    ];

    xdg.data.files."applications/rmpc-open.desktop".source = ./rmpc-open.desktop;

    xdg.config.files."rmpc/config.ron".source = pkgs.replaceVars ./config.ron {
      USER = config.user;
      LYRICS_BIN = "${lyricsScript}/bin/rmpc-lyrics";
      SOURCE = lib.optionalString (
        osConfig.mySystem.audio.monitorSource != null
      ) ''source: "${osConfig.mySystem.audio.monitorSource}",'';
    };

    xdg.config.files."rmpc/themes/triglavian.ron".source = ./triglavian.ron;

    persist."/persist".directories = [
      ".local/share/rmpc"
    ];
  };
}
