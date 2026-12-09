{
  lib,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.thunk.enable {
    packages = [pkgs.weegsware.thunk];

    # the model out-links are the gc roots for the weights, which are store paths created by `thunk models fetch`
    persist."/persist".directories = [
      ".local/share/thunk"
      # the old data dir, kept until the model links exist under thunk, since they are gc roots
      ".local/share/vyraj"
    ];
  };
}
