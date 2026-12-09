{
  lib,
  osConfig,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.mangohud.enable {
    xdg.config.files."MangoHud/MangoHud.conf".source = ./MangoHud.conf;
    xdg.config.files."MangoHud/presets.conf".source = ./presets.conf;
  };
}
