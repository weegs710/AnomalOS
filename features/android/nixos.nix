{
  lib,
  config,
  pkgs,
  ...
}: {
  options.mySystem.android.enable = lib.mkEnableOption "android";
  config = lib.mkIf config.mySystem.android.enable {
    users.users.${config.mySystem.user.name}.packages = [pkgs.android-tools];

    preservation.preserveAt."/persist".users.${config.mySystem.user.name}.directories = [
      ".android"
    ];
  };
}
