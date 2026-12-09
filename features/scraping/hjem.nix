{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # writeNu takes the script as a string, so the tools it runs by store path are substituted here
  withTools =
    lib.replaceStrings
    ["@FFMPEG@" "@NODE@" "@ADB@"]
    [
      "${pkgs.ffmpeg}/bin/ffmpeg"
      "${pkgs.nodejs}/bin/node"
      "${pkgs.android-tools}/bin/adb"
    ];

  script = name: files:
    files
    |> map builtins.readFile
    |> lib.concatStringsSep "\n"
    |> withTools
    |> pkgs.writers.writeNuBin name;

  yoink = script "yoink" [./lib.nu ./yoink.nu];
  snag = script "snag" [./lib.nu ./snag.nu];
  sync-music = script "sync-music" [./sync-music.nu];
in {
  config = lib.mkIf osConfig.mySystem.scraping.enable {
    packages = [
      pkgs.yt-dlp
      yoink
      snag
      sync-music
    ];

    # --set-dir writes config.json here and every run logs here
    persist."/persist".directories = [
      ".config/yoink"
      ".config/snag"
    ];
  };
}
