{
  config,
  lib,
  ...
}: let
  on = lib.mkDefault true;
in {
  options.mySystem.presets.gaming.enable = lib.mkEnableOption "the gaming preset";

  config = lib.mkIf config.mySystem.presets.gaming.enable {
    mySystem.gaming.enable = on;
    mySystem.d2launcher.enable = on;
    mySystem.dcss.enable = on;
    mySystem.es-de.enable = on;
    mySystem.eve.enable = on;
    mySystem.godot.enable = on;
    mySystem.heroic.enable = on;
    mySystem.mangohud.enable = on;
    services.pipewire.enable = on;
  };
}
