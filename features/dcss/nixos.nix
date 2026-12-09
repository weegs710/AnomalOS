{
  config,
  lib,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.dcss.enable = lib.mkEnableOption "dcss";
  config = lib.mkIf config.mySystem.dcss.enable {
    preservation.preserveAt."/persist".users.${username}.directories = [".crawl"];

    hjem.users.${username}.files.".crawl/init.txt".text = lib.replaceStrings ["@USER@"] [username] (
      builtins.readFile ./init.txt
    );
  };
}
