{
  config,
  lib,
  ...
}: let
  on = lib.mkDefault true;
  off = lib.mkDefault false;
in {
  options.mySystem.presets.desktop.enable = lib.mkEnableOption "the desktop preset";

  config = lib.mkIf config.mySystem.presets.desktop.enable {
    mySystem.desktop.enable = on;
    mySystem.scraping.enable = on;
    mySystem.autotrash.enable = on;
    mySystem.clipboard-bridge.enable = on;
    mySystem.firebot.enable = on;
    mySystem.zennotes.enable = on;
    mySystem.eve-opsec.enable = on;
    mySystem.mpd.enable = on;
    mySystem.kitty.enable = on;
    mySystem.mpv.enable = on;
    mySystem.noctalia.enable = on;
    mySystem.euphonica.enable = on;
    mySystem.wlrwk-umb.enable = on;
    mySystem.gajim.enable = on;
    mySystem.peepers.enable = on;
    mySystem.ballpaper.enable = on;
    mySystem.fresh.enable = on;
    mySystem.clips.enable = on;
    mySystem.vesktop.enable = on;
    mySystem.helium.enable = on;
    mySystem.fuck-data-brokers.enable = off;
    mySystem.xdg.enable = on;
    programs.umbriel.enable = on;
    programs.rummage.enable = on;
    programs.obs-studio.enable = on;
    services.pipewire.enable = on;
  };
}
