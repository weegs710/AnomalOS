{
  lib,
  config,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;
in {
  options.mySystem.autotrash.enable = lib.mkEnableOption "autotrash";
  config = lib.mkIf config.mySystem.autotrash.enable {
    users.users.${username}.packages = [
      pkgs.autotrash
      pkgs.udiskie
    ];

    hjem.users.${username}.systemd = {
      services.autotrash = {
        description = "Autotrash - automatic trash cleanup";
        serviceConfig = {
          Type = "oneshot";
          ExecStart = "${pkgs.autotrash}/bin/autotrash --days 30 --trash_limit 10240";
        };
      };

      timers.autotrash = {
        description = "Run autotrash daily";
        timerConfig = {
          OnCalendar = "daily";
          Persistent = true;
        };
        wantedBy = ["timers.target"];
      };

      targets.tray = {
        description = "System Tray";
        wantedBy = ["graphical-session.target"];
      };

      services.udiskie = {
        description = "udiskie - automount removable media";
        after = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        wantedBy = ["graphical-session.target"];

        # udiskie's tray "browse" action shells out to xdg-open, which isn't in the default user-service PATH
        path = [pkgs.xdg-utils];

        serviceConfig = {
          ExecStart = "${pkgs.udiskie}/bin/udiskie --tray";
          Restart = "on-failure";
        };
      };
    };
  };
}
