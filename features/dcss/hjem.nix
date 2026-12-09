{
  config,
  lib,
  osConfig,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.dcss.enable {
    persist."/persist".directories = [".crawl"];

    files.".crawl/init.txt".text = lib.replaceStrings ["@USER@"] [config.user] (
      builtins.readFile ./init.txt
    );
  };
}
