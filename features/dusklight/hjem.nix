{
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # the flake defines its package inline against its own nixpkgs import, so there is no file to call on the system pkgs
  dusklight = inputs.dusklight.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  config = lib.mkIf osConfig.mySystem.dusklight.enable {
    packages = [dusklight];

    xdg.data.files."TwilitRealm/Dusklight/config.json".source = ./config.json;

    persist."/persist" = {
      directories = [
        ".local/share/TwilitRealm/Dusklight/USA"
        ".local/share/TwilitRealm/Dusklight/texture_replacements"
      ];
      files = [
        ".local/share/TwilitRealm/Dusklight/achievements.json"
        ".local/share/TwilitRealm/Dusklight/dawn_cache.db"
        ".local/share/TwilitRealm/Dusklight/pipeline_cache.db"
        ".local/share/TwilitRealm/Dusklight/imgui.ini"
      ];
    };
  };
}
