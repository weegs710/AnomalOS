{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  homebrew = "${config.directory}/homebrew";
in {
  config = lib.mkIf osConfig.mySystem.gaming.enable {
    # plugins, themes and settings stay mutable so decky's own store can update them
    persist."/persist".directories = ["homebrew"];

    # Steam opens its CEF debugger on :8080 only when this file exists, and decky injects through it
    tmpfiles = ["f %h/.local/share/Steam/.cef-enable-remote-debugging 0644 - - -"];

    systemd.services.decky-loader = {
      description = "Decky Loader";
      wantedBy = ["default.target"];
      environment = {
        UNPRIVILEGED_PATH = homebrew;
        UNPRIVILEGED_USER = config.user;
        PLUGIN_PATH = "${homebrew}/plugins";
      };
      serviceConfig = {
        ExecStart = "${pkgs.weegsware.decky}/bin/decky-loader";
        WorkingDirectory = homebrew;
        # decky exits 0 when it gives up on a crash-looping Steam UI, so a clean exit stays down
        Restart = "on-failure";
        RestartSec = "5s";
      };
    };
  };
}
