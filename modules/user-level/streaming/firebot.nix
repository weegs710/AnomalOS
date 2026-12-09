{
  config,
  only,
  weegsware,
  ...
}: let
  username = config.mySystem.user.name;
in
  only.gate {tags = ["desktop"];} {
    users.users.${username}.packages = [weegsware.firebot];

    # twitch login, commands, effects and overlay settings
    preservation.preserveAt."/persist".users.${username}.directories = [".config/Firebot"];
  }
