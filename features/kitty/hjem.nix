{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.kitty.enable {
    packages = [pkgs.kitty];

    xdg.config.files."kitty/kitty.conf" = {
      source = ./kitty.conf;
      # copied at 0644 rather than symlinked because noctalia's kitty template rewrites this file in place
      type = "copy";
      permissions = "0644";
    };

    # noctalia renders themes/noctalia.conf in here at runtime
    persist."/persist".directories = [".config/kitty"];
  };
}
