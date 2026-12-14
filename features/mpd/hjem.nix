{
  config,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  # opening an audio file adds it to the queue and plays, whatever client is in front of mpd
  mpdOpen =
    builtins.readFile ./mpd-open.nu
    |> lib.replaceStrings ["@MPC@"] [(lib.getExe pkgs.mpc)]
    |> pkgs.writers.writeNuBin "mpd-open";
in {
  config = lib.mkIf osConfig.mySystem.mpd.enable {
    # mpd-mpris stays out of the profile: its XDG autostart entry dials :6600 while mpd listens only on the socket, so it fails every login
    packages = [
      pkgs.mpd
      mpdOpen
    ];

    xdg.data.files."applications/mpd-open.desktop".source = ./mpd-open.desktop;

    xdg.config.files."mpd/mpd.conf".source = pkgs.replaceVars ./mpd.conf {USER = config.user;};

    systemd.services.mpd = {
      description = "Music Player Daemon";
      documentation = [
        "man:mpd(1)"
        "man:mpd.conf(5)"
      ];
      after = [
        "network.target"
        "sound.target"
      ];
      wantedBy = ["default.target"];

      serviceConfig = {
        Type = "notify";
        ExecStart = "${pkgs.mpd}/bin/mpd --no-daemon ${config.directory}/.config/mpd/mpd.conf";
        Restart = "on-failure";
        RestartSec = 5;
        ProtectSystem = true;
        NoNewPrivileges = true;
        ProtectKernelTunables = true;
        ProtectControlGroups = true;
        RestrictRealtime = true;
      };
    };

    systemd.services.mpd-mpris = {
      description = "MPRIS2 bridge for MPD";
      after = ["mpd.service"];
      wantedBy = ["default.target"];
      environment = {
        MPD_HOST = "${config.directory}/.config/mpd/socket";
      };
      serviceConfig = {
        ExecStart = "${pkgs.mpd-mpris}/bin/mpd-mpris";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    persist."/persist".directories = [
      ".local/share/mpd"
    ];
  };
}
