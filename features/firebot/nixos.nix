{
  lib,
  config,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.firebot.enable = lib.mkEnableOption "firebot";
  config = lib.mkIf config.mySystem.firebot.enable {
    users.users.${username}.packages = [pkgs.weegsware.firebot];

    # twitch login, commands, effects and overlay settings
    preservation.preserveAt."/persist".users.${username}.directories = [".config/Firebot"];
  };
}
