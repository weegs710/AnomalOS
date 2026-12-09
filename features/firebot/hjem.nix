{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.firebot.enable {
    packages = [pkgs.weegsware.firebot];

    # twitch login, commands, effects and overlay settings
    persist."/persist".directories = [".config/Firebot"];
  };
}
