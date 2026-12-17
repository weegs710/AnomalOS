{
  config,
  inputs,
  lib,
  osConfig,
  pkgs,
  ...
}: let
  ballpaper = pkgs.callPackage "${inputs.ballpaper}/nix/package.nix" {};
  noctaliaSync =
    builtins.readFile ./noctalia-sync.nu
    |> lib.replaceStrings ["@NOCTALIA@"] [(lib.getExe config.programs.noctalia.package)]
    |> pkgs.writers.writeNuBin "ballpaper-noctalia-sync";
in {
  config = lib.mkIf osConfig.mySystem.ballpaper.enable (lib.mkMerge [
    {
      packages = [ballpaper];

      # the picker only starts ballpaperd when a wallpaper is applied, so nothing restores the last one at login without this
      systemd.services.ballpaperd = {
        description = "ballpaper wallpaper daemon";
        after = ["graphical-session.target"];
        partOf = ["graphical-session.target"];
        wantedBy = ["graphical-session.target"];
        serviceConfig = {
          # umbriel publishes the session environment after the target activates, so the unit inherits neither
          Environment = [
            "WAYLAND_DISPLAY=wayland-0"
            "UMBRIEL_SOCKET=%t/umbriel-wayland-0.sock"
          ];
          ExecStart = "${ballpaper}/bin/ballpaperd";
          Restart = "on-failure";
        };
      };

      # settings, buckets and the restored assignment, on a tmpfs root
      persist."/persist".directories = [
        ".config/ballpaper"
        ".local/state/ballpaper"
      ];
    }

    # noctalia generates its palette from the last path handed to wallpaper-set, and ballpaper draws the wallpaper now
    (lib.mkIf osConfig.mySystem.noctalia.enable {
      xdg.config.files."ballpaper/hooks.toml".source = (pkgs.formats.toml {}).generate "ballpaper-hooks.toml" {
        version = 1;
        hooks = [
          {
            event = "wallpaper";
            argv = [(lib.getExe noctaliaSync) "{output}" "{path}"];
          }
        ];
      };
    })
  ]);
}
