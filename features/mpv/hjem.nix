{
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # lua 5.2 is EOL with CVE-2021-43519 unfixed; luajit serves the same lua_compat interface
  mpv = pkgs.mpv.override {
    mpv-unwrapped = pkgs.mpv-unwrapped.override {lua5_2_compat = pkgs.luajit;};
  };
in {
  config = lib.mkIf osConfig.mySystem.mpv.enable {
    packages = [mpv];

    xdg.config.files."mpv/mpv.conf".source =
      pkgs.replaceVars ./mpv.conf {REFRESH = toString osConfig.mySystem.display.refresh;};

    persist."/persist".directories = [
      ".config/mpv"
      ".local/state/mpv"
    ];
  };
}
