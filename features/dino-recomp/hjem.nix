{
  lib,
  osConfig,
  pkgs,
  sources,
  ...
}: let
  fhs = pkgs.appimageTools.wrapType2 {
    pname = "dino-recomp-fhs";
    version = lib.removePrefix "v" sources.dino-recomp.version;
    inherit (sources.dino-recomp) src;
    # RT64 is a vulkan renderer and the appimage bundles no loader, so it needs one from the host FHS
    extraPkgs = pkgs: [pkgs.vulkan-loader];
  };

  # without APPIMAGE set the binary can't locate its bundled assets
  dino-recomp = pkgs.writeShellScriptBin "dino-recomp" ''
    export APPIMAGE=1
    exec ${fhs}/bin/dino-recomp-fhs "$@"
  '';
in {
  config = lib.mkIf osConfig.mySystem.dino-recomp.enable {
    packages = [dino-recomp];

    xdg.config.files."DinoPlanetRecompiled/graphics.json".source = ./graphics.json;

    persist."/persist" = {
      directories = [
        ".config/DinoPlanetRecompiled/mods"
        ".config/DinoPlanetRecompiled/mod_config"
        ".config/DinoPlanetRecompiled/saves"
      ];
      files = [
        ".config/DinoPlanetRecompiled/dino.z64"
        ".config/DinoPlanetRecompiled/general.json"
        ".config/DinoPlanetRecompiled/controls.json"
        ".config/DinoPlanetRecompiled/sound.json"
      ];
    };
  };
}
