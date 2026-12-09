{
  lib,
  config,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.writing-tools.enable = lib.mkEnableOption "writing-tools";
  config = lib.mkIf config.mySystem.writing-tools.enable {
    hjem.users.${username} = {
      xdg.data.files."pandoc/defaults/defaults.yaml".source = ./pandoc-defaults.yaml;
    };
  };
}
