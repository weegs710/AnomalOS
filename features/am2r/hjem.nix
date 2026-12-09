{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  gameDir = import ./_game-dir.nix osConfig.mySystem.paths.games;

  am2r = pkgs.buildFHSEnv {
    name = "am2r";
    multiArch = true;
    multiPkgs = p:
      with p; [
        (lib.getLib stdenv.cc.cc)
        libx11
        libxext
        libxrandr
        libxxf86vm
        curl
        libGLU
        libglvnd
        openal
        zlib
      ];
    runScript = "bash -c 'cd ${gameDir} && export LD_LIBRARY_PATH=${gameDir}/lib32:$LD_LIBRARY_PATH && exec ./runner'";
  };
in {
  config = lib.mkIf osConfig.mySystem.am2r.enable {
    packages = [am2r];

    xdg.config.files."AM2R/config.ini" = {
      source = ./config.ini;
      type = "copy";
      clobber = false;
      permissions = "0644";
    };

    persist."/persist".directories = [".config/AM2R"];
  };
}
