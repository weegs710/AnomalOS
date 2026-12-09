{pkgs, ...}: let
  logo = ../../assets/weegs710.webp;
  configFile = pkgs.replaceVars ./config.jsonc {LOGO = logo;};
  wrappedFastfetch = pkgs.symlinkJoin {
    name = "fastfetch-wrapped";
    paths = [pkgs.fastfetch];
    nativeBuildInputs = [pkgs.makeWrapper];
    postBuild = ''
      wrapProgram $out/bin/fastfetch \
        --add-flags "--config ${configFile}"
    '';
    meta.mainProgram = "fastfetch";
  };
in {
  packages = [wrappedFastfetch];
}
