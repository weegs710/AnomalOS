{
  config,
  lib,
  pkgs,
  ...
}: let
  work = "/mnt/media/.dinky-work";

  dinky = pkgs.writeShellApplication {
    name = "dinky";
    runtimeInputs = [pkgs.python3 pkgs.ffmpeg];
    text = ''exec python3 ${./dinky.py} "$@"'';
  };

  dinky-arr = pkgs.writeShellApplication {
    name = "dinky-arr";
    runtimeInputs = [pkgs.python3 pkgs.ffmpeg dinky];
    text = ''exec python3 ${./dinky-arr.py} "$@"'';
  };

  units = ["dinky-arr.service" "dinky-arr-window.service"];

  service = description: args: {
    inherit description;
    after = ["sonarr.service" "radarr.service"];
    serviceConfig = {
      Type = "exec";
      User = "dinky";
      Group = "media";
      UMask = "0002";
      ExecStart = "${dinky-arr}/bin/dinky-arr ${args}";
      LoadCredential = [
        "sonarr:${config.age.secrets.sonarr-api-key.path}"
        "radarr:${config.age.secrets.radarr-api-key.path}"
      ];
      Environment = ["TMPDIR=${work}/tmp"];
      # SIGTERM reaches only dinky-arr, so it can drop an encode cleanly and finish a swap before exiting
      KillMode = "mixed";
      TimeoutStopSec = "20min";
      Nice = 10;
      IOSchedulingClass = "idle";
      ProtectSystem = "strict";
      ReadWritePaths = ["/mnt/media"];
      ProtectHome = true;
      PrivateTmp = true;
      NoNewPrivileges = true;
    };
  };
in {
  config = lib.mkIf config.mySystem.media-stack.enable {
    environment.systemPackages = [dinky dinky-arr];

    # pinned because it owns files on the media pool, which outlives any uid allocation order
    users.users.dinky = {
      isSystemUser = true;
      uid = 987;
      group = "media";
    };

    systemd.tmpfiles.rules = [
      "d ${work}                  2770 dinky media - -"
      "d /mnt/media/torrents/dinky 2775 dinky media - -"
    ];

    systemd.services.dinky-arr =
      service "dinky every arr library file, no deadline" "--app sonarr radarr"
      // {conflicts = ["dinky-arr-window.service"];};

    systemd.services.dinky-arr-window =
      service "dinky every arr library file until the window closes" "--until 09:00 --app sonarr radarr"
      // {conflicts = ["dinky-arr.service"];};

    systemd.timers.dinky-arr-window = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "*-*-* 05:00:00 America/New_York";
        # a window missed while the box was off is skipped, not run mid-morning
        Persistent = false;
      };
    };

    # media members (weegs) start and stop the pipeline without a prompt; nothing else is granted
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (action.id == "org.freedesktop.systemd1.manage-units" && subject.isInGroup("media") &&
            ${builtins.toJSON units}.indexOf(action.lookup("unit")) >= 0 &&
            ["start", "stop", "restart"].indexOf(action.lookup("verb")) >= 0) {
          return polkit.Result.YES;
        }
        return polkit.Result.NOT_HANDLED;
      });
    '';
  };
}
