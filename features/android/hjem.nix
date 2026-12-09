{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.android.enable {
    packages = [pkgs.android-tools];

    persist."/persist".directories = [
      ".android"
    ];
  };
}
