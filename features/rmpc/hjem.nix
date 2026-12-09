{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  rmpcOpenScript = pkgs.writeTextFile {
    name = "rmpc-open";
    executable = true;
    destination = "/bin/rmpc-open";
    text = lib.replaceStrings ["@NUSHELL@"] ["${pkgs.nushell}"] (builtins.readFile ./rmpc-open.nu);
  };

  lyricsScript = pkgs.writeTextFile {
    name = "rmpc-lyrics";
    executable = true;
    destination = "/bin/rmpc-lyrics";
    text = lib.replaceStrings ["@NUSHELL@"] ["${pkgs.nushell}"] (
      builtins.readFile ./rmpc-lyrics.nu
    );
  };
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
