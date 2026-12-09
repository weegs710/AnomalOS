{
  config,
  lib,
  ...
}: let
  on = lib.mkDefault true;
in {
  options.mySystem.presets.server.enable = lib.mkEnableOption "the server preset";

  config = lib.mkIf config.mySystem.presets.server.enable {
    mySystem.media-stack.enable = on;
    services.searx.enable = on;
    services.adguardhome.enable = on;
    services.suricata.enable = on;
    services.dnscrypt-proxy.enable = on;
    services.jellyfin.enable = on;
    services.navidrome.enable = on;
    services.transmission.enable = on;
  };
}
