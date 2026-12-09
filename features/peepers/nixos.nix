{
  lib,
  config,
  inputs,
  pkgs,
  ...
}: let
  username = config.mySystem.user.name;
  peepers = pkgs.callPackage "${inputs.peepers}/package.nix" {};
  # peepers registers its tray item once, so wait for noctalia to own the watcher before starting
  waitForTray = pkgs.writeShellScript "peepers-wait-for-tray" ''
    for _ in $(seq 60); do
      busctl --user status org.kde.StatusNotifierWatcher >/dev/null 2>&1 && exit 0
      sleep 0.5
    done
  '';
in {
  options.mySystem.peepers.enable = lib.mkEnableOption "peepers";
  config = lib.mkIf config.mySystem.peepers.enable {
    users.users.${username}.packages = [peepers];

    # settings and benchmark history
    preservation.preserveAt."/persist".users.${username}.directories = [
      ".config/peepers"
      ".local/state/peepers"
    ];

    hjem.users.${username} = {
      systemd.services.peepers = {
        description = "peepers system monitor";
        after = [
          "graphical-session.target"
          "noctalia.service"
        ];
        partOf = [
          "graphical-session.target"
          "noctalia.service"
        ];
        wantedBy = ["graphical-session.target"];
        # commands typed into peepers' Run new task need the same programs a login shell finds
        path = [
          "/run/wrappers"
          "/etc/profiles/per-user/${username}"
          "/run/current-system/sw"
        ];
        serviceConfig = {
          # umbriel publishes the session environment after the target activates, so the unit inherits neither
          Environment = [
            "WAYLAND_DISPLAY=wayland-0"
            "DISPLAY=:0"
          ];
          ExecStartPre = waitForTray;
          ExecStart = "${peepers}/bin/peepers";
          Restart = "on-failure";
          RestartSec = 2;
        };
      };

      # copy-type and writable: peepers saves its settings in place, which a read-only store link would refuse; gui edits get pulled back with `peep-s` before a rebuild lays the repo copy down
      xdg.config.files = {
        "peepers/settings.toml" = {
          source = ./settings.toml;
          type = "copy";
          clobber = true;
          permissions = "0644";
        };

        # noctalia renders the colours peepers' Noctalia theme reads, from the template in the pinned repo
        "noctalia/peepers.toml".text = ''
          [theme.templates.user.peepers]
          input_path  = "${inputs.peepers}/packaging/noctalia/colors.toml"
          output_path = "$XDG_CONFIG_HOME/peepers/noctalia.toml"
        '';
      };
    };
  };
}
