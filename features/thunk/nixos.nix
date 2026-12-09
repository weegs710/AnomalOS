{
  lib,
  config,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.thunk.enable = lib.mkEnableOption "thunk";
  config = lib.mkIf config.mySystem.thunk.enable {
    users.users.${username}.packages = [pkgs.weegsware.thunk];

    # the model out-links are the gc roots for the weights, which are store paths created by `thunk models fetch`
    preservation.preserveAt."/persist".users.${username}.directories = [
      ".local/share/thunk"
      # the old data dir, kept until the model links exist under thunk, since they are gc roots
      ".local/share/vyraj"
    ];
  };
}
