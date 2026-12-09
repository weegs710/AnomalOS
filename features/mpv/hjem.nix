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

    xdg.config.files."mpv/mpv.conf".text =
      lib.replaceStrings ["@REFRESH@"] [(toString osConfig.mySystem.display.refresh)]
      (builtins.readFile ./mpv.conf);

    persist."/persist".directories = [
      ".config/mpv"
      ".local/state/mpv"
    ];
  };
}
