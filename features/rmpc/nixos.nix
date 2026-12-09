{
  config,
  pkgs,
  lib,
  ...
}: let
  username = config.mySystem.user.name;
  homeDir = config.users.users.${username}.home;
  lyricsDir = "${homeDir}/.local/share/rmpc/lyrics";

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
  options.mySystem.rmpc.enable = lib.mkEnableOption "rmpc";
  config = lib.mkIf config.mySystem.rmpc.enable {
    users.users.${username}.packages = [
      pkgs.rmpc
      pkgs.cava
      lyricsScript
      rmpcOpenScript
    ];

    hjem.users.${username} = {
      xdg.data.files."applications/rmpc-open.desktop".source = ./rmpc-open.desktop;

      xdg.config.files."rmpc/config.ron".text =
        lib.replaceStrings
        ["@USER@" "@LYRICS_BIN@" "@SOURCE@"]
        [
          username
          "${lyricsScript}/bin/rmpc-lyrics"
          (lib.optionalString (
            config.mySystem.audio.monitorSource != null
          ) ''source: "${config.mySystem.audio.monitorSource}",'')
        ]
        (builtins.readFile ./config.ron);

      xdg.config.files."rmpc/themes/triglavian.ron".source = ./triglavian.ron;
    };

    systemd.user.tmpfiles.users.${username}.rules = [
      "d ${lyricsDir} 0755 - - -"
    ];

    preservation.preserveAt."/persist".users.${username}.directories = [
      ".local/share/rmpc"
    ];
  };
}
