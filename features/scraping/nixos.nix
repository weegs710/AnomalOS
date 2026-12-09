{lib, ...}: {
  options.mySystem.scraping.enable = lib.mkEnableOption "scraping";
}
