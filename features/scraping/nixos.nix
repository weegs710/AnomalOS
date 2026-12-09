{
  lib,
  config,
  ...
}: {
  options.mySystem.scraping.enable = lib.mkEnableOption "scraping";
  config = lib.mkIf config.mySystem.scraping.enable {
    environment.shellAliases = {
      yoink = "nu ~/.config/yoink/yoink.nu";
      snag = "nu ~/.config/snag/snag.nu";
      sync-music = "nu ~/.config/sync-music/sync-music.nu";
    };
  };
}
