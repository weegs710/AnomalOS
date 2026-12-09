{
  config,
  lib,
  ...
}: let
  on = lib.mkDefault true;
in {
  options.mySystem.presets.dev.enable = lib.mkEnableOption "the dev preset";

  config = lib.mkIf config.mySystem.presets.dev.enable {
    mySystem.dev.enable = on;
    mySystem.android.enable = on;
    mySystem.writing-tools.enable = on;
    mySystem.thunk.enable = on;
    mySystem.servers.enable = on;
    programs.shop.enable = on;
  };
}
