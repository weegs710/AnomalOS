{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.dcss.enable {
    persist."/persist".directories = [".crawl"];

    files.".crawl/init.txt".source = pkgs.replaceVars ./init.txt {USER = config.user;};
  };
}
