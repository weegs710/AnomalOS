{
  lib,
  config,
  osConfig,
  pkgs,
  ...
}: {
  config = lib.mkIf osConfig.mySystem.servers.enable {
    packages = [pkgs.miniserve];

    # per-user units: a global systemd.user.services also runs in the greeter's manager, where /home/<user> is unreadable
    systemd.services = {
      weegs-dev = {
        description = "weegs.dev - local dev server";
        after = ["network.target"];
        wantedBy = ["default.target"];

        serviceConfig = {
          ExecStart = "${pkgs.miniserve}/bin/miniserve -i 127.0.0.1 --port 1111 --index index.html ${config.directory}/repo/private/weegs.dev/sites/weegs.dev/public";
          Restart = "on-failure";
          RestartSec = 5;
        };
      };
    };
  };
}
