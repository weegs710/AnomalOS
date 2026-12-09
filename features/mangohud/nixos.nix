{
  lib,
  config,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.mangohud.enable = lib.mkEnableOption "mangohud";
  config = lib.mkIf config.mySystem.mangohud.enable {
    hjem.users.${username} = {
      xdg.config.files."MangoHud/MangoHud.conf".source = ./MangoHud.conf;
      xdg.config.files."MangoHud/presets.conf".source = ./presets.conf;
    };
  };
}
